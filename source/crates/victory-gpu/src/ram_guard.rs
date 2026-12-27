//! Small UMA machines only. This policy touches spare allocations, never the
//! resources referenced by a command list or an in-flight frame.
use std::sync::atomic::{AtomicU8, Ordering::Relaxed};

static LEVEL: AtomicU8 = AtomicU8::new(0);
const MIB: u64 = 1 << 20;

pub(crate) fn level() -> u8 {
    LEVEL.load(Relaxed)
}

pub(crate) fn idle_cap() -> usize {
    cap_for(level())
}

fn cap_for(band: u8) -> usize {
    match band {
        0 => 512 << 20,
        1 => 192 << 20,
        2 => 96 << 20,
        _ => 48 << 20,
    }
}

fn next(old: u8, available: u64, committed_room: u64, local: Option<(u64,u64)>) -> u8 {
    let free = available.min(committed_room) / MIB;
    let pct = match local {
        Some((budget, usage)) if budget > 0 => u128::from(usage) * 100 / u128::from(budget),
        _ => 0,
    };
    // Recovery thresholds are intentionally higher than the entry thresholds.
    if free <= 384 || pct >= 97 || (old >= 3 && (free < 640 || pct >= 94)) { 3 }
    else if free <= 768 || pct >= 93 || (old >= 2 && (free < 1100 || pct >= 90)) { 2 }
    else if free <= 1536 || pct >= 86 || (old >= 1 && (free < 2048 || pct >= 80)) { 1 }
    else { 0 }
}

pub(super) fn update(available: u64, commit: u64, local: Option<(u64,u64)>) {
    let old = level();
    let band = next(old, available, commit, local);
    LEVEL.store(band, Relaxed);
    let trimmed = if band > 0 { crate::shadow::trim_free_snapshots(idle_cap()) } else { 0 };
    if old != band || trimmed > 0 {
        let (budget,used) = local.unwrap_or_default();
        tracing::info!(band, free_mib=available/MIB, commit_room_mib=commit/MIB,
            dxgi_local_mib=used/MIB, dxgi_budget_mib=budget/MIB,
            snapshot_cap_mib=idle_cap() >> 20, released_bytes=trimmed,
            "UMA RAM guard: idle caches only");
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn ram_levels_and_hysteresis() {
        let sample = |old,n: u64| next(old,n*MIB,u64::MAX,None);
        assert_eq!(sample(0,252),3);
        assert_eq!(sample(3,512),3);
        assert_eq!(sample(3,700),2);
        assert_eq!(sample(2,1000),2);
        assert_eq!(sample(2,1300),1);
        assert_eq!(sample(1,1900),1);
        assert_eq!(sample(1,2048),0);
        assert_eq!(next(0,u64::MAX,350*MIB,None),3);
    }

    #[test]
    fn hardware_budget_is_optional_and_never_added_to_system_ram() {
        let sample = |used: u64| next(0,4<<30,4<<30,Some((7706*MIB,used*MIB)));
        assert_eq!(sample(4096),0);
        assert_eq!(sample(6843),1);
        assert_eq!(sample(7300),2);
        assert_eq!(sample(7510),3);
        assert_eq!(next(0,3<<30,3<<30,Some((0,8000*MIB))),0);
        assert_eq!(cap_for(3),48<<20);
    }
}

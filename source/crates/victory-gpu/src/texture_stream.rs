//! UMA pressure from the real DXGI LOCAL budget, independent of user soft caps.
use std::{
    collections::{HashMap, HashSet},
    sync::atomic::{AtomicU8, Ordering::Relaxed},
};
static BAND: AtomicU8 = AtomicU8::new(0);
pub(crate) fn level() -> u8 {
    BAND.load(Relaxed)
}
fn band(was: u8, budget: u64, used: u64) -> u8 {
    if budget == 0 {
        return 0;
    }
    let pct = used as u128 * 100 / budget as u128;
    if pct >= 93 || (was >= 2 && pct >= 89) {
        2
    } else if pct >= 85 || (was >= 1 && pct >= 80) {
        1
    } else {
        0
    }
}
pub(crate) fn update(budget: u64, used: u64) {
    BAND.store(band(level(), budget, used), Relaxed);
}
// Emptying part of a heap rarely returns memory to Windows. Accelerate
// only heaps for which every registered occupant is already a candidate.
pub(crate) fn complete(placed: &HashMap<usize, usize>, raws: &[usize]) -> Vec<bool> {
    let candidates: HashSet<_> = raws.iter().copied().collect();
    let hot: HashSet<_> = placed
        .iter()
        .filter_map(|(ptr, id)| (!candidates.contains(ptr)).then_some(*id))
        .collect();
    raws.iter()
        .map(|raw| *raw != 0 && placed.get(raw).is_some_and(|id| !hot.contains(id)))
        .collect()
}
#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn transitions() {
        assert_eq!(band(0, 7706, 7302), 2);
        assert_eq!(band(2, 100, 90), 2);
        assert_eq!(band(2, 100, 88), 1);
        assert_eq!(band(1, 100, 79), 0);
        assert_eq!(band(2, 0, 8000), 0);
    }
    #[test]
    fn mixed() {
        let m = HashMap::from([(11, 1), (12, 1), (21, 2), (22, 2)]);
        assert_eq!(
            complete(&m, &[0, 11, 21, 22, 11, 77]),
            [false, false, true, true, false, false]
        );
    }
}

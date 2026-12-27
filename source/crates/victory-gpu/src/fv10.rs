use std::sync::OnceLock;
pub fn flag(key: &str, slot: &OnceLock<bool>) -> bool {
    *slot.get_or_init(|| std::env::var(key).as_deref() == Ok("1"))
}
pub fn sorted() -> bool {
    static V: OnceLock<bool> = OnceLock::new();
    flag("VICTORY_FV_POOL", &V)
}
pub fn unique() -> bool {
    static V: OnceLock<bool> = OnceLock::new();
    flag("VICTORY_FV_UNIQUE", &V)
}
pub fn fit(pool: &[Vec<u8>], n: usize, max: usize) -> Option<usize> {
    let i = pool.partition_point(|v| v.capacity() >= n).checked_sub(1)?;
    (pool[i].capacity() <= max).then_some(i)
}
pub fn limit(avail: u64) -> usize {
    match avail >> 20 {
        0..=767 => 64 << 20,
        768..=1535 => 192 << 20,
        _ => 512 << 20,
    }
}
pub fn cap() -> usize {
    const NORMAL: usize = 512 << 20;
    #[cfg(windows)]
    {
        use std::sync::atomic::{AtomicUsize, Ordering::Relaxed};
        use windows_sys::Win32::System::SystemInformation::{GlobalMemoryStatusEx, MEMORYSTATUSEX};
        static ENABLE: OnceLock<bool> = OnceLock::new();
        static UMA: OnceLock<bool> = OnceLock::new();
        let aggressive = flag("VICTORY_FV_PRESSURE", &ENABLE);
        if !aggressive && !super::fast_returns() { return NORMAL; }
        if !*UMA.get_or_init(crate::host::host_uma) {
            return NORMAL;
        }
        static LAST: AtomicUsize = AtomicUsize::new(NORMAL);
        static COUNT: AtomicUsize = AtomicUsize::new(0);
        if COUNT.fetch_add(1, Relaxed) % 64 == 0 {
            // SAFETY: zeroed integer fields, structure size initialized before Windows fills it.
            let mut m: MEMORYSTATUSEX = unsafe { std::mem::zeroed() };
            m.dwLength = std::mem::size_of_val(&m) as u32;
            // SAFETY: m is a valid writable status record.
            if unsafe { GlobalMemoryStatusEx(&mut m) } != 0 {
                // Keep room for a large hot snapshot even under pressure.
                let bytes = if aggressive { limit(m.ullAvailPhys) }
                    else if m.ullAvailPhys < (1024 << 20) { 192 << 20 }
                    else if m.ullAvailPhys < (1536 << 20) { 320 << 20 }
                    else { NORMAL };
                LAST.store(bytes, Relaxed);
            }
        }
        LAST.load(Relaxed)
    }
    #[cfg(not(windows))]
    {
        NORMAL
    }
}
pub fn differs(a: &[u8], b: &[u8]) -> bool {
    #[cfg(target_arch = "x86_64")]
    {
        static V: OnceLock<bool> = OnceLock::new();
        if flag("VICTORY_FV_SIMD", &V)
            && a.len() == b.len()
            && std::is_x86_feature_detected!("avx2")
        {
            // SAFETY: CPU checked, both slices have equal length.
            return unsafe { fast(a, b) };
        }
    }
    a != b
}
#[cfg(target_arch = "x86_64")]
#[target_feature(enable = "avx2")]
unsafe fn fast(a: &[u8], b: &[u8]) -> bool {
    use std::arch::x86_64::*;
    let mut i = 0;
    while i + 128 <= a.len() {
        // SAFETY: all four unaligned 32-byte loads fit in each slice.
        unsafe {
            let d = |n: usize| {
                _mm256_xor_si256(
                    _mm256_loadu_si256(a.as_ptr().add(i + n).cast()),
                    _mm256_loadu_si256(b.as_ptr().add(i + n).cast()),
                )
            };
            let x = _mm256_or_si256(_mm256_or_si256(d(0), d(32)), _mm256_or_si256(d(64), d(96)));
            if _mm256_testz_si256(x, x) == 0 {
                return true;
            }
        }
        i += 128;
    }
    a[i..] != b[i..]
}
#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn exact() {
        for n in [0, 1, 31, 127, 128, 129, 255, 256, 65535, 65536] {
            let a = vec![1u8; n + 1];
            let mut b = vec![1u8; n];
            assert!(!differs(&a[1..], &b));
            for i in (0..n.min(256)).chain(n.saturating_sub(2)..n) {
                b[i] = 0;
                assert!(differs(&a[1..], &b));
                b[i] = 1;
            }
        }
    }
    #[test]
    fn best_fit() {
        let pool: Vec<Vec<u8>> = [8192, 4096, 4096, 128].map(Vec::with_capacity).into();
        for n in 1..9000 {
            assert_eq!(
                fit(&pool, n, n * 4).map(|i| pool[i].capacity()),
                pool.iter()
                    .map(Vec::capacity)
                    .filter(|&c| c >= n && c <= 4 * n)
                    .min()
            );
        }
    }
    #[test]
    fn caps() {
        assert_eq!(limit(700 << 20), 64 << 20);
        assert_eq!(limit(768 << 20), 192 << 20);
        assert_eq!(limit(1536 << 20), 512 << 20);
    }
}

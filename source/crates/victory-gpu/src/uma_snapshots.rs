//! Scratch space for the UMA return path. Only buffers no longer owned by
//! a submission enter this pool. Keep the smallest fitting lookup logarithmic.
pub(super) struct SnapshotPool {
    pub(super) free: Vec<Vec<u8>>,
    pub(super) bytes: usize,
}

impl SnapshotPool {
    pub(super) const fn new() -> Self {
        Self { free: Vec::new(), bytes: 0 }
    }

    pub(super) fn take(&mut self, n: usize, max: usize) -> Option<Vec<u8>> {
        let i = self.free.partition_point(|v| v.capacity() >= n).checked_sub(1)?;
        if self.free[i].capacity() > max { return None; }
        let mut v = self.free.remove(i);
        self.bytes -= v.capacity();
        v.clear();
        Some(v)
    }

    pub(super) fn recycle(&mut self, v: Vec<u8>, count: usize, budget: usize) -> Vec<Vec<u8>> {
        let i = self.free.partition_point(|b| b.capacity() >= v.capacity());
        self.bytes += v.capacity();
        self.free.insert(i, v);
        self.trim(count, budget)
    }

    pub(super) fn trim(&mut self, count: usize, budget: usize) -> Vec<Vec<u8>> {
        let mut keep = self.free.len();
        while keep > count || (self.bytes > budget && keep > 0) {
            keep -= 1;
            self.bytes -= self.free[keep].capacity();
        }
        if keep == self.free.len() { Vec::new() } else { self.free.split_off(keep) }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn mixed_reuse_matches_best_fit_and_accounting() {
        let mut p = SnapshotPool::new();
        let mut reference = vec![];
        for i in 0..2048 {
            let size = ((i * 677) % 63 + 1) * 128;
            let cap = if i % 5 == 0 { 32768 } else { 65536 };
            p.recycle(Vec::with_capacity(size), 15, cap);
            reference.push(size);
            reference.sort_unstable_by(|a,b| b.cmp(a));
            while reference.len() > 15 || reference.iter().sum::<usize>() > cap { reference.pop(); }
            if i % 3 != 0 {
                let n = i * 431 % 9000;
                let idx = reference.iter().rposition(|&v| v >= n && v <= n + 1024);
                assert_eq!(p.take(n, n+1024).map(|v| v.capacity()), idx.map(|j| reference.remove(j)));
            }
            assert_eq!(p.bytes,reference.iter().sum::<usize>());
            assert_eq!(p.free.len(), reference.len());
        }
    }
    #[test]
    fn trim_without_waiting_for_a_new_return() {
        let mut p = SnapshotPool::new();
        for n in [64, 32, 16] { p.recycle(Vec::with_capacity(n), 8, 128); }
        let live = p.take(32,32).unwrap();
        let released = p.trim(8,48);
        assert_eq!(released.iter().map(|v|v.capacity()).sum::<usize>(),80);
        assert_eq!(p.bytes,0);
        assert_eq!(live.capacity(),32);
    }

    #[test]
    fn pressure_trim_never_releases_a_checked_out_snapshot() {
        let mut p = SnapshotPool::new();
        p.recycle(vec![7;4096],8,8192);
        let mut active = p.take(4096,4096).unwrap();
        active.extend([42;128]);
        p.recycle(vec![3;4096],8,0);
        assert_eq!(p.bytes,0);
        assert_eq!(active,[42;128]);
    }
}

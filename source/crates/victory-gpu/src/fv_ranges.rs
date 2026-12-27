//! Share comparisons only within one frozen submission. A partial piece
//! cannot inherit a hit caused by bytes outside the requested interval.
type Scan = (usize, usize, usize, usize, usize);
type Hits = Vec<(usize, usize)>;
pub(super) fn compare_once(
    scans: Vec<Scan>,
    piece: usize,
    compare: impl FnOnce(Vec<Scan>) -> Vec<Hits>,
) -> Vec<Hits> {
    use std::cmp::Reverse;
    if scans.len() < 2 {
        return compare(scans);
    }
    let mut order: Vec<_> = (0..scans.len()).collect();
    order.sort_unstable_by_key(|&i| {
        let (a, b, c, l, r) = scans[i];
        (a, b, c, l, Reverse(r))
    });
    let mut parent: Option<usize> = None;
    let mut work = Vec::with_capacity(scans.len());
    let mut owners = vec![0; scans.len()];
    let mut saved = 0;
    for i in order {
        let (a, b, c, l, r) = scans[i];
        if let Some(k) = parent {
            let (x, y, z, start, end) = work[k];
            if (a, b, c) == (x, y, z)
                && l >= start
                && r <= end
                && (l == start || c.wrapping_add(l) % piece == 0)
                && (r == end || c.wrapping_add(r) % piece == 0)
            {
                owners[i] = k;
                saved += r.saturating_sub(l);
                continue;
            }
        }
        owners[i] = work.len();
        if parent.is_none_or(|k| {
            let (x, y, z, _, end) = work[k];
            (x, y, z) != (a, b, c) || r > end
        }) {
            parent = Some(work.len())
        }
        work.push(scans[i]);
    }
    if saved == 0 {
        return compare(scans);
    }
    let hits = compare(work);
    scans
        .iter()
        .zip(owners)
        .map(|(&(_, _, _, l, r), k)| {
            let h = &hits[k];
            let first = h.partition_point(|&(at, _)| at < l);
            let end = h.partition_point(|&(at, _)| at < r);
            h[first..end].to_vec()
        })
        .collect()
}
#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn same_backing_only() {
        let s = vec![
            (1, 2, 3, 1, 5),
            (1, 2, 3, 0, 9),
            (1, 2, 3, 2, 5),
            (1, 7, 3, 1, 5),
            (1, 2, 3, 0, 9),
        ];
        let got = compare_once(s, 4, |w| {
            assert_eq!(w.len(), 3);
            vec![vec![(0, 1), (1, 4), (5, 4)], vec![], vec![(1, 4)]]
        });
        assert_eq!(got[0], [(1, 4)]);
        assert!(got[2].is_empty());
        assert_eq!(got[1], got[4]);
        assert_eq!(got[3], [(1, 4)]);
    }
}

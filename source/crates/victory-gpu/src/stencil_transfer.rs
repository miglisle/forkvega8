//! One owned scratch buffer per stencil twin. Whole subresources only.
//! D3D12 supplies the layout once at creation time. Rebase each group at
//! offset zero, preserving row pitches, subresource order and alignment.
use windows::Win32::Graphics::Direct3D12::{
    D3D12_PLACED_SUBRESOURCE_FOOTPRINT as Row, ID3D12Resource,
};

pub(crate) struct StencilTransfer {
    pub buffer: ID3D12Resource,
    pub rows: Box<[Row]>,
    pub chunk: usize,
}

pub(super) fn plan(rows: &mut [Row], bytes: u64, compact: bool) -> (usize, u64) {
    let n = rows.len();
    if !compact || n < 2 || bytes < 2 << 20 || bytes == u64::MAX
        || rows[0].Offset != 0 || rows[n-1].Offset >= bytes
        || rows.windows(2).any(|w| w[0].Offset >= w[1].Offset || w[1].Offset % 512 != 0)
    {
        return (n, bytes);
    }
    // Bound additional transitions. A single large depth/stencil slice cannot
    // be divided into arbitrary rectangles under the D3D12 copy rules.
    let chunk = n.div_ceil(4);
    let mut peak = 0;
    for start in (0..n).step_by(chunk) {
        let end = rows.get(start + chunk).map_or(bytes, |r| r.Offset);
        peak = peak.max(end - rows[start].Offset);
    }
    if bytes - peak < (1 << 20) { return (n, bytes); }
    for batch in rows.chunks_mut(chunk) {
        let base = batch[0].Offset;
        for r in batch { r.Offset -= base; }
    }
    (chunk, peak)
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn every_original_byte_fits_in_the_reused_scratch() {
        for n in 1usize..=129 {
            let mut bytes = 0u64;
            let mut rows = Vec::new();
            for i in 0..n {
                rows.push(Row { Offset: bytes, ..Default::default() });
                bytes += (1 + (i as u64 * 79 % 64)) * 65536;
            }
            bytes -= 17; // the final row can end before its alignment boundary
            let original = rows.clone();
            let (chunk, peak) = plan(&mut rows, bytes, true);
            assert!(n.div_ceil(chunk) <= 4);
            for (i, row) in rows.iter().enumerate() {
                let base = original[i / chunk * chunk].Offset;
                assert_eq!(row.Offset + base, original[i].Offset);
                let end = original.get(i + 1).map_or(bytes, |r| r.Offset);
                assert!(end - base <= peak);
                assert_eq!(row.Offset % 512, 0);
            }
        }
    }

    #[test]
    fn opt_out_and_small_or_single_transfers_are_unchanged() {
        let mut a = [Row::default(); 4];
        for (i,r) in a.iter_mut().enumerate() { r.Offset = (i as u64) << 21; }
        assert_eq!(plan(&mut a,8<<20,false),(4,8<<20));
        assert_eq!(plan(&mut a[..1],8<<20,true),(1,8<<20));
        assert_eq!(plan(&mut a,8<<20,true),(1,2<<20));
        assert!(a.iter().all(|r|r.Offset==0));
        a[1].Offset=512;
        assert_eq!(plan(&mut a[..2],1024,true),(2,1024));
    }
}

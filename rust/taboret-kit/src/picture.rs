//! The main colours of a picture.

use std::collections::HashSet;
use std::io::Cursor;
use std::path::Path;

use image::{DynamicImage, ImageReader, Limits, imageops::FilterType};

use crate::Colour;
use crate::colour::distance;

pub const EXTENSIONS: [&str; 8] = ["png", "jpg", "jpeg", "webp", "gif", "bmp", "tif", "tiff"];

pub fn is_picture(path: &Path) -> bool {
    path.extension().is_some_and(|e| EXTENSIONS.iter().any(|known| e.eq_ignore_ascii_case(known)))
}

/// None when it can't be read. What the file says it is counts, not its name.
pub fn load(path: &Path) -> Option<DynamicImage> {
    decode(&std::fs::read(path).ok()?)
}

pub fn decode(data: &[u8]) -> Option<DynamicImage> {
    let mut reader = ImageReader::new(Cursor::new(data)).with_guessed_format().ok()?;
    // A small file can claim to be an enormous picture.
    let mut limits = Limits::default();
    limits.max_alloc = Some(1 << 30);
    reader.limits(limits);
    reader.decode().ok()
}

/// Most common first. None when there is nothing opaque in it.
pub fn colours(picture: &DynamicImage, count: usize) -> Option<Vec<Colour>> {
    // Grouped in OKLab, where distance is close to how different colours look.
    let small = picture.resize_exact(64, 64, FilterType::Triangle).to_rgba8();
    let opaque = small.pixels().filter(|p| p[3] > 200);
    let points: Vec<[f64; 3]> = opaque.map(|p| Colour::from_bytes(p[0], p[1], p[2]).lab()).collect();
    let first = *points.first()?;
    // Each start is the point farthest from the others: small accents get in, and the result never varies.
    let mut centres = vec![first];
    let mut nearest: Vec<f64> = points.iter().map(|p| distance(*p, first)).collect();
    while centres.len() < count {
        let Some(far) = (0..points.len()).max_by(|a, b| nearest[*a].total_cmp(&nearest[*b])) else { break };
        if nearest[far] <= 0.0009 {
            break;
        }
        centres.push(points[far]);
        for (near, point) in nearest.iter_mut().zip(&points) {
            *near = near.min(distance(*point, points[far]));
        }
    }
    let mut sizes = vec![0usize; centres.len()];
    for _ in 0..12 {
        let mut sums = vec![[0.0; 3]; centres.len()];
        sizes.fill(0);
        for p in &points {
            let gap = |k: &usize| distance(*p, centres[*k]);
            let k = (0..centres.len()).min_by(|a, b| gap(a).total_cmp(&gap(b))).unwrap_or(0);
            (0..3).for_each(|i| sums[k][i] += p[i]);
            sizes[k] += 1;
        }
        for k in (0..centres.len()).filter(|k| sizes[*k] > 0) {
            centres[k] = sums[k].map(|v| v / sizes[k] as f64);
        }
    }
    let mut order: Vec<usize> = (0..centres.len()).filter(|k| sizes[*k] > 0).collect();
    order.sort_by_key(|k| std::cmp::Reverse(sizes[*k]));
    let mut seen = HashSet::new();
    let colour = |k: usize| {
        let [l, a, b] = centres[k];
        Colour::from_oklch(l, a.hypot(b), b.atan2(a).to_degrees())
    };
    Some(order.into_iter().map(colour).filter(|c| seen.insert(c.hex())).collect())
}

//! Adobe Swatch Exchange: big-endian blocks of named colours.

use crate::palette_file::Unreadable;
use crate::{Colour, Palette, Swatch};

pub fn data(palette: &Palette) -> Vec<u8> {
    let mut out = b"ASEF\x00\x01\x00\x00".to_vec();
    out.extend((palette.swatches.len() as u32 + 2).to_be_bytes());
    block(0xC001, &name(&palette.name), &mut out);
    for swatch in &palette.swatches {
        let mut body = name(&swatch.name);
        body.extend(b"RGB ");
        for v in [swatch.colour.red, swatch.colour.green, swatch.colour.blue] {
            body.extend((v as f32).to_be_bytes());
        }
        body.extend(2u16.to_be_bytes());
        block(0x0001, &body, &mut out);
    }
    block(0xC002, &[], &mut out);
    out
}

fn block(kind: u16, body: &[u8], out: &mut Vec<u8>) {
    out.extend(kind.to_be_bytes());
    out.extend((body.len() as u32).to_be_bytes());
    out.extend(body);
}

fn name(text: &str) -> Vec<u8> {
    let units: Vec<u16> = text.encode_utf16().take(1000).chain([0]).collect();
    let length = units.len() as u16;
    std::iter::once(length).chain(units).flat_map(u16::to_be_bytes).collect()
}

/// Reads RGB, CMYK and grey entries. Lab is skipped.
pub fn read(data: &[u8], fallback: &str) -> Result<Palette, Unreadable> {
    let mut reader = Reader(data);
    if reader.bytes(4)? != b"ASEF" {
        return Err(Unreadable("This isn't an ASE file.".into()));
    }
    reader.uint32()?;
    let count = reader.uint32()?;
    let mut palette = Palette::new(fallback, Vec::new());
    for _ in 0..count {
        let kind = reader.uint16()?;
        let length = reader.uint32()? as usize;
        let mut block = Reader(reader.bytes(length)?);
        if kind == 0xC001 {
            let group = block.string()?;
            if !group.is_empty() {
                palette.name = group;
            }
        } else if kind == 0x0001 {
            let title = block.string()?;
            let colour = match block.bytes(4)? {
                b"RGB " => Colour::new(block.float()?, block.float()?, block.float()?),
                b"Gray" => {
                    let v = block.float()?;
                    Colour::new(v, v, v)
                }
                // Without the document's profile this is only an approximation.
                b"CMYK" => {
                    let (c, m, y, k) = (block.float()?, block.float()?, block.float()?, block.float()?);
                    Colour::new((1.0 - c) * (1.0 - k), (1.0 - m) * (1.0 - k), (1.0 - y) * (1.0 - k))
                }
                _ => continue,
            };
            palette.swatches.push(Swatch::new(&title, colour));
        }
    }
    Ok(palette)
}

/// Every read is bounds-checked: the file comes from outside.
struct Reader<'a>(&'a [u8]);

impl<'a> Reader<'a> {
    fn bytes(&mut self, count: usize) -> Result<&'a [u8], Unreadable> {
        let cut = || Unreadable("This ASE file is cut short.".into());
        let (head, rest) = self.0.split_at_checked(count).ok_or_else(cut)?;
        self.0 = rest;
        Ok(head)
    }
    fn uint16(&mut self) -> Result<u16, Unreadable> {
        Ok(self.bytes(2)?.iter().fold(0, |n, b| n << 8 | u16::from(*b)))
    }
    fn uint32(&mut self) -> Result<u32, Unreadable> {
        Ok(self.bytes(4)?.iter().fold(0, |n, b| n << 8 | u32::from(*b)))
    }
    fn float(&mut self) -> Result<f64, Unreadable> {
        Ok(f64::from(f32::from_bits(self.uint32()?)))
    }
    fn string(&mut self) -> Result<String, Unreadable> {
        let count = self.uint16()?;
        let units = (0..count).map(|_| self.uint16()).collect::<Result<Vec<_>, _>>()?;
        let end = units.iter().position(|u| *u == 0).unwrap_or(units.len());
        Ok(String::from_utf16_lossy(&units[..end]))
    }
}

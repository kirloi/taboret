use serde::{Deserialize, Serialize};

use crate::Colour;

/// How people with a colour vision deficiency see a colour.
#[derive(Clone, Copy, Debug, PartialEq, Serialize, Deserialize)]
pub enum Vision {
    Normal,
    Protanopia,
    Deuteranopia,
    Tritanopia,
    Achromatopsia,
}

impl Vision {
    pub const ALL: [Self; 5] =
        [Self::Normal, Self::Protanopia, Self::Deuteranopia, Self::Tritanopia, Self::Achromatopsia];

    /// Machado, Oliveira and Fernandes, 2009, at full severity, on linear RGB.
    fn matrix(self) -> Option<[[f64; 3]; 3]> {
        Some(match self {
            Self::Normal => return None,
            Self::Protanopia => [
                [0.152286, 1.052583, -0.204868],
                [0.114503, 0.786281, 0.099216],
                [-0.003882, -0.048116, 1.051998],
            ],
            Self::Deuteranopia => [
                [0.367322, 0.860646, -0.227968],
                [0.280085, 0.672501, 0.047413],
                [-0.011820, 0.042940, 0.968881],
            ],
            Self::Tritanopia => [
                [1.255528, -0.076749, -0.178779],
                [-0.078411, 0.930809, 0.147602],
                [0.004733, 0.691367, 0.303900],
            ],
            Self::Achromatopsia => [[0.2126, 0.7152, 0.0722]; 3],
        })
    }

    pub fn see(self, colour: Colour) -> Colour {
        let Some(m) = self.matrix() else { return colour };
        let light = [colour.red, colour.green, colour.blue].map(Colour::linear);
        let row = |r: [f64; 3]| Colour::encoded((0..3).map(|i| r[i] * light[i]).sum::<f64>().max(0.0));
        Colour::new(row(m[0]), row(m[1]), row(m[2]))
    }
}

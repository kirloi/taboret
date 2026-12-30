//! Where windows go: the layouts, what each edge of the screen does, and the sums.

use serde::{Deserialize, Serialize};

pub const COLUMNS: i32 = 12;
pub const ROWS: i32 = 6;
pub const GAPS: [i32; 4] = [0, 6, 12, 20];

/// In the screen's own pixels, y down.
#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct Rect {
    pub left: i32,
    pub top: i32,
    pub right: i32,
    pub bottom: i32,
}

impl Rect {
    pub fn new(left: i32, top: i32, width: i32, height: i32) -> Self {
        Self { left, top, right: left + width, bottom: top + height }
    }

    pub fn width(&self) -> i32 {
        self.right - self.left
    }

    pub fn height(&self) -> i32 {
        self.bottom - self.top
    }

    pub fn contains(&self, (x, y): (i32, i32)) -> bool {
        (self.left..self.right).contains(&x) && (self.top..self.bottom).contains(&y)
    }

    /// The point itself, or the closest one inside.
    fn nearest(&self, (x, y): (i32, i32)) -> (i32, i32) {
        (x.min(self.right - 1).max(self.left), y.min(self.bottom - 1).max(self.top))
    }

    fn centred(&self, width: i32, height: i32) -> Self {
        let (width, height) = (width.min(self.width()), height.min(self.height()));
        let left = self.left + (self.width() - width) / 2;
        Self::new(left, self.top + (self.height() - height) / 2, width, height)
    }

    /// For a window that can't change size: the middle of `place`, kept inside the screen.
    pub fn keeping_size(&self, place: &Rect, screen: &Rect) -> Self {
        let middle = |from: i32, to: i32, size: i32, start: i32, end: i32| {
            (from + (to - from - size) / 2).min(end - size).max(start)
        };
        Self::new(
            middle(place.left, place.right, self.width(), screen.left, screen.right),
            middle(place.top, place.bottom, self.height(), screen.top, screen.bottom),
            self.width(),
            self.height(),
        )
    }

    /// The same place and proportions on another screen.
    pub fn moved(&self, from: &Rect, to: &Rect) -> Self {
        let along = |v: i32, from: (i32, i32), to: (i32, i32)| {
            let part = f64::from(v - from.0) / f64::from((from.1 - from.0).max(1));
            to.0 + (part * f64::from(to.1 - to.0)).round() as i32
        };
        let x = |v| along(v, (from.left, from.right), (to.left, to.right));
        let y = |v| along(v, (from.top, from.bottom), (to.top, to.bottom));
        Self { left: x(self.left), top: y(self.top), right: x(self.right), bottom: y(self.bottom) }
    }

    /// Whether a window went from here to `now` by being dragged. Pulling an edge leaves the
    /// opposite one still; dragging moves both. Sizes can't tell: a maximised window shrinks
    /// when it is dragged, and one that changes screen can grow.
    pub fn was_dragged_to(&self, now: &Rect) -> bool {
        (self.left != now.left && self.right != now.right)
            || (self.top != now.top && self.bottom != now.bottom)
    }
}

/// Part of the screen, on the grid it is drawn on. 12 by 6 holds halves, thirds, quarters and
/// sixths exactly.
#[derive(Clone, Copy, Debug, PartialEq, Serialize, Deserialize)]
pub struct Cells {
    pub column: i32,
    pub row: i32,
    pub width: i32,
    pub height: i32,
}

impl Cells {
    fn is_valid(&self) -> bool {
        let fits =
            |from: i32, size: i32, all: i32| (0..all).contains(&from) && (1..=all - from).contains(&size);
        fits(self.column, self.width, COLUMNS) && fits(self.row, self.height, ROWS)
    }
}

/// For a centred window, at a scale of 100%.
#[derive(Clone, Copy, Debug, PartialEq, Serialize, Deserialize)]
pub struct Size {
    pub width: i32,
    pub height: i32,
}

impl Size {
    fn is_valid(&self) -> bool {
        [self.width, self.height].iter().all(|v| (200..=10_000).contains(v))
    }
}

/// A place for a window: part of the screen, or its centre.
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct WindowZone {
    pub id: String,
    pub name: String,
    /// None centres the window.
    pub cells: Option<Cells>,
    /// The size of a centred window. None keeps the one it has.
    pub size: Option<Size>,
}

impl WindowZone {
    /// `gap` is the space around and between windows, already at the screen's scale.
    pub fn frame(&self, window: &Rect, screen: &Rect, gap: i32, scale: f64) -> Rect {
        let Some(cells) = self.cells else {
            let sized = |v: i32| (f64::from(v) * scale).round() as i32;
            let (width, height) =
                self.size.map_or((window.width(), window.height()), |s| (sized(s.width), sized(s.height)));
            return screen.centred(width, height);
        };
        // Half the gap comes off the screen and half off each window, so every space is equal.
        // The other half takes the odd pixel.
        let (outer, inner) = (gap / 2, gap - gap / 2);
        // Edges are rounded, not sizes: neighbours then always share the same edge.
        let edge = |start: i32, end: i32, cell: i32, all: i32| {
            let (start, end) = (start + outer, end - inner);
            start + (f64::from(end - start) * f64::from(cell) / f64::from(all)).round() as i32
        };
        let x = |column| edge(screen.left, screen.right, column, COLUMNS);
        let y = |row| edge(screen.top, screen.bottom, row, ROWS);
        Rect {
            left: x(cells.column) + inner,
            top: y(cells.row) + inner,
            right: x(cells.column + cells.width) - outer,
            bottom: y(cells.row + cells.height) - outer,
        }
    }

    pub fn is_whole_screen(&self) -> bool {
        self.cells == Some(Cells { column: 0, row: 0, width: COLUMNS, height: ROWS })
    }

    /// The same place, whatever its name.
    fn is_same_place(&self, other: &Self) -> bool {
        self.cells == other.cells && self.size == other.size
    }

    fn is_valid(&self) -> bool {
        !self.id.is_empty()
            && match self.cells {
                Some(cells) => cells.is_valid(),
                None => self.size.is_none_or(|s| s.is_valid()),
            }
    }

    /// Ready-made ones, the Mac's. Their ids never change: shortcuts are kept by them.
    pub fn ready() -> Vec<Self> {
        let zone = |id: &str, name: &str, column, row, width, height| Self {
            id: id.into(),
            name: name.into(),
            cells: Some(Cells { column, row, width, height }),
            size: None,
        };
        let centre =
            |id: &str, name: &str, size| Self { id: id.into(), name: name.into(), cells: None, size };
        vec![
            zone("left-half", "Left half", 0, 0, 6, 6),
            zone("right-half", "Right half", 6, 0, 6, 6),
            zone("bottom-left", "Bottom left", 0, 3, 6, 3),
            zone("maximise", "Maximise", 0, 0, 12, 6),
            centre("centre", "Centre", Some(Size { width: 1200, height: 720 })),
            zone("top-half", "Top half", 0, 0, 12, 3),
            zone("bottom-half", "Bottom half", 0, 3, 12, 3),
            zone("top-left", "Top left", 0, 0, 6, 3),
            zone("top-right", "Top right", 6, 0, 6, 3),
            zone("bottom-right", "Bottom right", 6, 3, 6, 3),
            zone("left-third", "Left third", 0, 0, 4, 6),
            zone("centre-third", "Centre third", 4, 0, 4, 6),
            zone("right-third", "Right third", 8, 0, 4, 6),
            zone("left-two-thirds", "Left two thirds", 0, 0, 8, 6),
            zone("right-two-thirds", "Right two thirds", 4, 0, 8, 6),
            centre("centre-same-size", "Centre, same size", None),
        ]
    }
}

/// Where a dragged window can be dropped.
#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub enum ScreenEdge {
    TopLeft,
    Top,
    TopRight,
    Left,
    Right,
    BottomLeft,
    Bottom,
    BottomRight,
}

impl ScreenEdge {
    /// The places a point touches, the most exact first: a corner, then its edge.
    fn at((x, y): (i32, i32), screen: &Rect, scale: f64) -> Vec<Self> {
        let (edge, corner) = ((4.0 * scale) as i32, (140.0 * scale) as i32);
        let (from_left, from_right) = (x - screen.left, screen.right - 1 - x);
        let (from_top, from_bottom) = (y - screen.top, screen.bottom - 1 - y);
        let is_corner = |a: i32, b: i32| (a <= edge && b <= corner) || (b <= edge && a <= corner);
        let corners = [
            (Self::TopLeft, is_corner(from_left, from_top)),
            (Self::TopRight, is_corner(from_right, from_top)),
            (Self::BottomLeft, is_corner(from_left, from_bottom)),
            (Self::BottomRight, is_corner(from_right, from_bottom)),
        ];
        let edges = [
            (Self::Left, from_left <= edge),
            (Self::Right, from_right <= edge),
            (Self::Top, from_top <= edge),
            (Self::Bottom, from_bottom <= edge),
        ];
        let corner = corners.into_iter().find(|(_, touches)| *touches);
        corner.into_iter().chain(edges.into_iter().filter(|(_, touches)| *touches)).map(|(e, _)| e).collect()
    }
}

/// The user's layouts, and what each edge does.
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct WindowPlan {
    pub zones: Vec<WindowZone>,
    pub edges: std::collections::BTreeMap<ScreenEdge, String>,
}

impl Default for WindowPlan {
    fn default() -> Self {
        let edges = [
            (ScreenEdge::Left, "left-half"),
            (ScreenEdge::Right, "right-half"),
            (ScreenEdge::BottomLeft, "bottom-left"),
            (ScreenEdge::Top, "maximise"),
        ];
        Self {
            zones: WindowZone::ready().into_iter().take(5).collect(),
            edges: edges.map(|(edge, id)| (edge, id.to_string())).into(),
        }
    }
}

impl WindowPlan {
    pub fn zone(&self, id: &str) -> Option<&WindowZone> {
        self.zones.iter().find(|z| z.id == id)
    }

    /// What dropping a window here does. The edges are those of `free`, the screen without its
    /// taskbar: while a window is dragged Windows can stop the pointer there. A corner with
    /// nothing set does what its edge does.
    pub fn zone_at(&self, point: (i32, i32), whole: &Rect, free: &Rect, scale: f64) -> Option<&WindowZone> {
        if !whole.contains(point) {
            return None;
        }
        ScreenEdge::at(free.nearest(point), free, scale)
            .iter()
            .find_map(|edge| self.zone(self.edges.get(edge)?))
    }

    /// The ready-made ones that aren't in use.
    pub fn others(&self) -> Vec<WindowZone> {
        let is_new = |ready: &WindowZone| !self.zones.iter().any(|z| z.is_same_place(ready));
        WindowZone::ready().into_iter().filter(is_new).collect()
    }

    /// A ready-made one, or a new one to draw on. Gives its id.
    pub fn add(&mut self, ready: Option<&str>) -> String {
        let found = ready.and_then(|id| WindowZone::ready().into_iter().find(|z| z.id == id));
        let mut zone = found.unwrap_or_else(|| WindowZone {
            id: crate::new_id(),
            name: "New layout".into(),
            cells: Some(Cells { column: 3, row: 1, width: 6, height: 4 }),
            size: None,
        });
        // The one it came as may have been drawn again since, and still be here.
        if self.zone(&zone.id).is_some() {
            zone.id = crate::new_id();
        }
        let id = zone.id.clone();
        self.zones.push(zone);
        id
    }

    /// Puts a changed one in its place. One that isn't here or falls outside the grid is refused.
    pub fn change(&mut self, zone: WindowZone) -> bool {
        let found = self.zones.iter_mut().find(|z| z.id == zone.id && zone.is_valid());
        found.map(|z| *z = zone).is_some()
    }

    pub fn remove(&mut self, id: &str) {
        self.zones.retain(|z| z.id != id);
        self.edges.retain(|_, zone| zone != id);
    }

    pub fn set_edge(&mut self, edge: ScreenEdge, zone: Option<String>) {
        match zone.filter(|id| self.zone(id).is_some()) {
            Some(id) => drop(self.edges.insert(edge, id)),
            None => drop(self.edges.remove(&edge)),
        }
    }

    /// False when a layout falls outside the grid, or two have the same id.
    pub fn is_valid(&self) -> bool {
        let ids: std::collections::BTreeSet<_> = self.zones.iter().map(|z| &z.id).collect();
        ids.len() == self.zones.len() && self.zones.iter().all(WindowZone::is_valid)
    }
}

//! The Mac's tests for window layouts, and what only Windows needs.

use taboret_kit::window_zone::{Cells, Rect, ScreenEdge, Size, WindowPlan, WindowZone};

// A second screen, left of the main one: negative and odd numbers.
const SCREEN: Rect = Rect { left: -1727, top: 25, right: 0, bottom: 1076 };
const WINDOW: Rect = Rect { left: 0, top: 0, right: 800, bottom: 600 };

fn frame(id: &str, gap: i32) -> Rect {
    WindowZone::ready().iter().find(|z| z.id == id).unwrap().frame(&WINDOW, &SCREEN, gap, 1.0)
}

#[test]
fn everything_stays_on_the_screen() {
    for zone in WindowZone::ready() {
        for (gap, scale) in [(0, 1.0), (9, 1.5), (10, 1.0), (40, 2.0)] {
            let f = zone.frame(&WINDOW, &SCREEN, gap, scale);
            assert!(f.width() > 0 && f.height() > 0, "{}", zone.name);
            assert!(f.left >= SCREEN.left && f.top >= SCREEN.top, "{}", zone.name);
            assert!(f.right <= SCREEN.right && f.bottom <= SCREEN.bottom, "{}", zone.name);
        }
    }
}

#[test]
fn neighbours_meet_exactly_and_every_gap_is_the_same() {
    assert_eq!(frame("left-half", 0).right, frame("right-half", 0).left);
    assert_eq!(frame("left-third", 0).right, frame("centre-third", 0).left);
    assert_eq!(frame("centre-third", 0).right, frame("right-third", 0).left);
    assert_eq!(frame("maximise", 0), SCREEN);
    // An odd one too: 6 px at 150% is 9.
    for gap in [9, 10] {
        assert_eq!(frame("right-half", gap).left - frame("left-half", gap).right, gap);
        assert_eq!(frame("left-half", gap).left - SCREEN.left, gap);
        assert_eq!(SCREEN.right - frame("right-half", gap).right, gap);
        assert_eq!(SCREEN.bottom - frame("maximise", gap).bottom, gap);
    }
}

#[test]
fn centre_keeps_the_size_unless_too_big() {
    let f = frame("centre-same-size", 0);
    assert_eq!((f.width(), f.height()), (800, 600));
    let centre = WindowZone::ready().into_iter().find(|z| z.id == "centre-same-size").unwrap();
    assert_eq!(centre.frame(&Rect::new(0, 0, 5000, 5000), &SCREEN, 0, 1.0), SCREEN);
    let f = frame("centre", 0);
    assert_eq!((f.width(), f.height()), (1200, 720));
    let large = Rect::new(0, 0, 3840, 2160);
    let f = WindowPlan::default().zones[4].frame(&WINDOW, &large, 0, 2.0);
    assert_eq!(f, Rect::new(720, 360, 2400, 1440));
}

#[test]
fn edges_do_what_they_are_told_and_corners_fall_back() {
    let mut plan = WindowPlan::default();
    let at = |plan: &WindowPlan, x: i32, y: i32| {
        plan.zone_at((SCREEN.left + x, SCREEN.top + y), &SCREEN, &SCREEN, 1.0)
            .map(|z| z.name.clone())
            .unwrap_or_default()
    };
    assert_eq!((at(&plan, 0, 500), at(&plan, 1726, 500)), ("Left half".into(), "Right half".into()));
    assert_eq!((at(&plan, 800, 0), at(&plan, 0, 1040)), ("Maximise".into(), "Bottom left".into()));
    assert!([(800, 1050), (800, 500), (-50, 500)].iter().all(|(x, y)| at(&plan, *x, *y).is_empty()));
    assert_eq!((at(&plan, 0, 10), at(&plan, 20, 0)), ("Left half".into(), "Maximise".into()));
    let corner = plan.add(Some("top-left"));
    plan.set_edge(ScreenEdge::TopLeft, Some(corner.clone()));
    plan.set_edge(ScreenEdge::Right, None);
    assert_eq!((at(&plan, 0, 10), at(&plan, 20, 0)), ("Top left".into(), "Top left".into()));
    assert!(at(&plan, 1726, 500).is_empty());
    plan.remove(&corner);
    assert_eq!(at(&plan, 0, 10), "Left half");
    assert!(!plan.edges.contains_key(&ScreenEdge::TopLeft));
    // Never one that isn't there.
    plan.set_edge(ScreenEdge::Top, Some("gone".into()));
    assert!(!plan.edges.contains_key(&ScreenEdge::Top));
}

#[test]
fn the_edges_are_where_the_taskbar_ends() {
    let plan = WindowPlan::default();
    let whole = Rect::new(0, 0, 3440, 1440);
    let at = |free: Rect, point| plan.zone_at(point, &whole, &free, 1.0).map(|z| z.id.as_str());
    let on_the_left = Rect { left: 48, ..whole };
    // Where Windows stops the pointer, and over the taskbar itself.
    assert_eq!([48, 0].map(|x| at(on_the_left, (x, 700))), [Some("left-half"); 2]);
    assert_eq!(at(on_the_left, (60, 700)), None);
    let on_top = Rect { top: 40, ..whole };
    assert_eq!([40, 0].map(|y| at(on_top, (1700, y))), [Some("maximise"); 2]);
    assert_eq!(at(whole, (-1, 700)), None);
}

#[test]
fn dragging_is_told_from_pulling_an_edge() {
    let from = Rect::new(100, 100, 800, 600);
    assert!(from.was_dragged_to(&Rect::new(0, 100, 800, 600)));
    assert!(from.was_dragged_to(&Rect::new(100, 90, 800, 600)));
    // A maximised one shrinks as it leaves the top.
    assert!(Rect::new(0, 0, 1920, 1040).was_dragged_to(&Rect::new(300, 20, 800, 600)));
    let pulled = [
        Rect { left: 0, ..from },
        Rect { right: 1200, ..from },
        Rect { left: 0, top: 0, ..from },
        Rect { right: 1200, bottom: 900, ..from },
    ];
    assert!(pulled.iter().all(|now| !from.was_dragged_to(now)) && !from.was_dragged_to(&from));
}

#[test]
fn the_next_screen_keeps_the_proportions() {
    let (from, to) = (Rect::new(0, 0, 1920, 1040), Rect::new(1920, 0, 3840, 2080));
    assert_eq!(Rect::new(960, 0, 960, 1040).moved(&from, &to), Rect::new(3840, 0, 1920, 2080));
}

#[test]
fn one_that_cannot_change_size_goes_to_the_middle_of_its_place() {
    let half = Rect::new(0, 0, 960, 1040);
    let screen = Rect::new(0, 0, 1920, 1040);
    assert_eq!(Rect::new(500, 500, 400, 300).keeping_size(&half, &screen), Rect::new(280, 370, 400, 300));
    // Wider than its place: on the screen all the same.
    assert_eq!(Rect::new(500, 500, 1200, 300).keeping_size(&half, &screen).left, 0);
}

#[test]
fn layouts_are_added_changed_and_refused() {
    let mut plan = WindowPlan::default();
    let names: Vec<_> = plan.zones.iter().map(|z| z.name.as_str()).collect();
    assert_eq!(names, ["Left half", "Right half", "Bottom left", "Maximise", "Centre"]);
    assert_eq!(plan.others().len(), WindowZone::ready().len() - 5);
    let mut left = plan.zones[0].clone();
    left.cells = Some(Cells { column: 0, row: 0, width: 5, height: 6 });
    assert!(plan.change(left.clone()));
    // Its first place is free again, and its id isn't.
    assert!(plan.others().iter().any(|z| z.id == "left-half"));
    assert_ne!(plan.add(Some("left-half")), "left-half");
    assert!(plan.is_valid());
    let bad = Some(Cells { column: 8, row: 0, width: 40, height: 6 });
    assert!(!plan.change(WindowZone { cells: bad, ..left.clone() }));
    let tiny = Some(Size { width: 1, height: 1 });
    assert!(!plan.change(WindowZone { cells: None, size: tiny, ..left.clone() }));
    let text = serde_json::to_string(&plan).unwrap();
    assert_eq!(serde_json::from_str::<WindowPlan>(&text).unwrap(), plan);
    plan.zones[0].cells = bad;
    assert!(!plan.is_valid());
    plan.zones[0] = plan.zones[1].clone();
    assert!(!plan.is_valid());
}

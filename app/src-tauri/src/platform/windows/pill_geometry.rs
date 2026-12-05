//! Where the pill sits on Windows, as plain arithmetic (no window, no monitor): it rests against the top or the bottom
//! edge of a monitor's work area (the screen minus the taskbar), anywhere along that edge. The default is the top
//! centre, where the Mac's notch would be.

/// A rectangle in physical pixels, as a monitor's work area is given.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Rect {
    pub x: i32,
    pub y: i32,
    pub width: i32,
    pub height: i32,
}

/// The edge the pill rests against. It opens away from it: downward from the top, upward from the bottom.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Edge {
    Top,
    Bottom,
}

impl Edge {
    pub fn name(self) -> &'static str {
        match self {
            Edge::Top => "top",
            Edge::Bottom => "bottom",
        }
    }

    pub fn named(name: &str) -> Edge {
        if name == "top" {
            Edge::Top
        } else {
            Edge::Bottom
        }
    }
}

/// Room left between the pill and the side of the work area, in logical pixels.
pub const SIDE_MARGIN: f64 = 12.0;

/// Where on its edge the pill is: `along` is the centre of the pill, 0 at the left of the work area, 1 at the right.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Spot {
    pub edge: Edge,
    pub along: f64,
}

/// Top centre, hanging from the top of the work area like the Mac's notch.
pub const DEFAULT_SPOT: Spot = Spot {
    edge: Edge::Top,
    along: 0.5,
};

/// Bottom right, above the taskbar (where the pill rested by default before 2026-12-01; used by the tests below).
#[cfg(test)]
pub const BOTTOM_RIGHT: Spot = Spot {
    edge: Edge::Bottom,
    along: 1.0,
};

/// The window's frame (x, y, width, height in physical pixels) for a pill of `width`×`height` logical pixels at
/// `spot` on a work area of that `scale`. The pill never leaves the work area, so an `along` of 1 is "against the
/// right side" whatever the pill's width (open or at rest).
pub fn frame(work: Rect, scale: f64, spot: Spot, width: f64, height: f64) -> Rect {
    let scale = if scale.is_finite() && scale > 0.0 { scale } else { 1.0 };
    let width = ((width * scale).round() as i32).min(work.width).max(1);
    let height = ((height * scale).round() as i32).min(work.height).max(1);
    let margin = (SIDE_MARGIN * scale).round() as i32;
    let along = if spot.along.is_finite() {
        spot.along.clamp(0.0, 1.0)
    } else {
        1.0
    };
    let centre = work.x as f64 + along * work.width as f64;
    let lowest = work.x + margin;
    let highest = work.x + work.width - margin - width;
    let x = if highest < lowest {
        work.x + (work.width - width) / 2
    } else {
        ((centre - width as f64 / 2.0).round() as i32).clamp(lowest, highest)
    };
    let y = match spot.edge {
        Edge::Top => work.y,
        Edge::Bottom => work.y + work.height - height,
    };
    Rect { x, y, width, height }
}

/// Where a dragged pill goes: the edge nearer the pointer, and the pointer's place along it. `grab` is how far right
/// of the pill's centre the pointer took hold of it, so the pill doesn't jump under the pointer.
pub fn follow(work: Rect, pointer_x: i32, pointer_y: i32, grab: i32) -> Spot {
    let edge = if pointer_y < work.y + work.height / 2 {
        Edge::Top
    } else {
        Edge::Bottom
    };
    let along = if work.width > 0 {
        ((pointer_x - grab - work.x) as f64 / work.width as f64).clamp(0.0, 1.0)
    } else {
        1.0
    };
    Spot { edge, along }
}

/// Whether the point is on that rectangle.
pub fn contains(rect: Rect, x: i32, y: i32) -> bool {
    x >= rect.x && x < rect.x + rect.width && y >= rect.y && y < rect.y + rect.height
}

/// Which of the monitors (by name) the saved spot is on. None when no monitor was saved or it is gone (unplugged,
/// renamed): then the pill goes back to its default place on the primary monitor.
pub fn saved_monitor(saved: Option<&str>, names: &[Option<String>]) -> Option<usize> {
    let saved = saved?;
    names.iter().position(|name| name.as_deref() == Some(saved))
}

#[cfg(test)]
mod tests {
    use super::*;

    /// 1920×1080 with a 48-pixel taskbar at the bottom.
    const WORK: Rect = Rect {
        x: 0,
        y: 0,
        width: 1920,
        height: 1032,
    };

    #[test]
    fn rests_at_the_top_centre_by_default() {
        let at = frame(WORK, 1.0, DEFAULT_SPOT, 180.0, 36.0);
        assert_eq!(
            at,
            Rect {
                x: 960 - 90,
                y: 0,
                width: 180,
                height: 36
            }
        );
        let open = frame(WORK, 1.0, DEFAULT_SPOT, 264.0, 200.0);
        assert_eq!((open.x, open.y), (960 - 132, 0));
    }

    #[test]
    fn rests_bottom_right_above_the_taskbar_when_dragged_there() {
        let at = frame(WORK, 1.0, BOTTOM_RIGHT, 180.0, 36.0);
        assert_eq!(
            at,
            Rect {
                x: 1920 - 12 - 180,
                y: 1032 - 36,
                width: 180,
                height: 36
            }
        );
    }

    #[test]
    fn opening_keeps_it_against_the_right_side_and_grows_upward() {
        let open = frame(WORK, 1.0, BOTTOM_RIGHT, 264.0, 200.0);
        assert_eq!(open.x + open.width, 1920 - 12);
        assert_eq!(open.y + open.height, 1032);
    }

    #[test]
    fn scales_with_the_monitor() {
        let at = frame(WORK, 1.5, BOTTOM_RIGHT, 180.0, 36.0);
        assert_eq!(at.width, 270);
        assert_eq!(at.height, 54);
        assert_eq!(at.x, 1920 - 18 - 270);
    }

    #[test]
    fn at_the_top_it_hangs_from_the_work_area() {
        let work = Rect {
            x: 1920,
            y: 40,
            width: 1280,
            height: 984,
        };
        let at = frame(
            work,
            1.0,
            Spot {
                edge: Edge::Top,
                along: 0.5,
            },
            180.0,
            36.0,
        );
        assert_eq!(at.y, 40);
        assert_eq!(at.x, 1920 + 640 - 90);
    }

    #[test]
    fn never_leaves_the_work_area() {
        let left = frame(
            WORK,
            1.0,
            Spot {
                edge: Edge::Bottom,
                along: -3.0,
            },
            180.0,
            36.0,
        );
        assert_eq!(left.x, 12);
        let nan = frame(
            WORK,
            f64::NAN,
            Spot {
                edge: Edge::Bottom,
                along: f64::NAN,
            },
            180.0,
            36.0,
        );
        assert_eq!(nan.x, 1920 - 12 - 180);
        let narrow = Rect {
            x: 0,
            y: 0,
            width: 100,
            height: 30,
        };
        let squeezed = frame(narrow, 1.0, BOTTOM_RIGHT, 180.0, 36.0);
        assert_eq!((squeezed.x, squeezed.width, squeezed.height), (0, 100, 30));
    }

    #[test]
    fn dragging_follows_the_pointer_along_the_nearer_edge() {
        let spot = follow(WORK, 960, 1000, 0);
        assert_eq!(spot.edge, Edge::Bottom);
        assert!((spot.along - 0.5).abs() < 1e-9);
        let up = follow(WORK, 480, 100, 0);
        assert_eq!(up.edge, Edge::Top);
        assert!((up.along - 0.25).abs() < 1e-9);
        let held_right_of_centre = follow(WORK, 1000, 1000, 40);
        assert!((held_right_of_centre.along - 0.5).abs() < 1e-9);
        assert_eq!(follow(WORK, 5000, 1000, 0).along, 1.0);
    }

    #[test]
    fn a_missing_monitor_means_the_default_place() {
        let names = vec![
            Some(r"\\.\DISPLAY1".to_string()),
            Some(r"\\.\DISPLAY2".to_string()),
            None,
        ];
        assert_eq!(saved_monitor(Some(r"\\.\DISPLAY2"), &names), Some(1));
        assert_eq!(saved_monitor(Some(r"\\.\DISPLAY3"), &names), None);
        assert_eq!(saved_monitor(None, &names), None);
    }

    #[test]
    fn edges_round_trip_by_name() {
        assert_eq!(Edge::named(Edge::Top.name()), Edge::Top);
        assert_eq!(Edge::named(Edge::Bottom.name()), Edge::Bottom);
        assert_eq!(Edge::named("left"), Edge::Bottom);
        assert!(contains(WORK, 0, 0));
        assert!(!contains(WORK, 1920, 0));
    }
}

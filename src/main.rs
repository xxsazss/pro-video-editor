use pro_video_core::{ClipSegment, cubic_bezier_ease};

fn main() {
    let seg = ClipSegment::new(2.0, 3.0).expect("Valid segment");
    let eased = cubic_bezier_ease(0.5, 0.42, 0.58);
    println!("Core Ready | {:?} | Eased(0.5)={:.4}", seg, eased);
}

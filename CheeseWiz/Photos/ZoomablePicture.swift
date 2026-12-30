import SwiftUI

enum Zoom {
    fileprivate static let greatest: CGFloat = 6
    /// What a double tap or a double-click goes to, and back from.
    fileprivate static let close: CGFloat = 2.5

    /// One step in or out, for VoiceOver.
    static func next(after zoom: CGFloat, isCloser: Bool) -> CGFloat {
        min(max(isCloser ? zoom * 1.5 : zoom / 1.5, 1), greatest)
    }
}

/// Keeps the zoom of a picture's view and the one SwiftUI knows the same, whichever of them
/// changes. The view changes it while a finger moves, and is not to be set back meanwhile.
@MainActor
private final class ZoomLink {
    private var known: CGFloat = 1
    var tell: (CGFloat) -> Void = { _ in }

    func viewChanged(to zoom: CGFloat) {
        guard abs(zoom - known) > 0.001 else { return }
        known = zoom
        tell(zoom)
    }

    /// Whether the view has to follow.
    func isNew(_ zoom: CGFloat) -> Bool {
        defer { known = zoom }
        return zoom != known
    }
}

#if os(iOS)
    /// A picture shown whole, to be pinched, double-tapped and moved about.
    struct ZoomablePicture: UIViewRepresentable {
        let picture: CGImage
        @Binding var zoom: CGFloat

        func makeUIView(context: Context) -> ZoomingView { ZoomingView() }

        func updateUIView(_ view: ZoomingView, context: Context) {
            view.picture = picture
            view.link.tell = { zoom = $0 }
            if view.link.isNew(zoom) { view.zoomScale = zoom }
        }
    }

    final class ZoomingView: UIScrollView, UIScrollViewDelegate {
        fileprivate let link = ZoomLink()
        private let pictureView = UIImageView()
        private var fittedSize = CGSize.zero

        /// The same picture in more pixels or fewer takes the place of the one before, however
        /// far that is zoomed in.
        var picture: CGImage? {
            didSet {
                guard picture !== oldValue else { return }
                pictureView.image = picture.map { UIImage(cgImage: $0) }
                setNeedsLayout()
            }
        }

        init() {
            super.init(frame: .zero)
            delegate = self
            maximumZoomScale = Zoom.greatest
            showsHorizontalScrollIndicator = false
            showsVerticalScrollIndicator = false
            contentInsetAdjustmentBehavior = .never
            addSubview(pictureView)
            let doubleTap = UITapGestureRecognizer(target: self, action: #selector(doubleTapped))
            doubleTap.numberOfTapsRequired = 2
            addGestureRecognizer(doubleTap)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError() }

        override func layoutSubviews() {
            super.layoutSubviews()
            if bounds.size != fittedSize { fit() }
            // In the middle for as long as it is smaller than its place.
            pictureView.center = CGPoint(
                x: max(contentSize.width, bounds.width) / 2,
                y: max(contentSize.height, bounds.height) / 2
            )
        }

        private func fit() {
            guard let picture, bounds.width > 0, bounds.height > 0 else { return }
            fittedSize = bounds.size
            zoomScale = 1
            let size = CGSize(width: picture.width, height: picture.height)
            let scale = min(bounds.width / size.width, bounds.height / size.height)
            contentSize = CGSize(width: size.width * scale, height: size.height * scale)
            pictureView.bounds.size = contentSize
        }

        func viewForZooming(in scrollView: UIScrollView) -> UIView? { pictureView }

        func scrollViewDidZoom(_ scrollView: UIScrollView) { link.viewChanged(to: zoomScale) }

        @objc private func doubleTapped(_ tap: UITapGestureRecognizer) {
            guard zoomScale == 1 else { return setZoomScale(1, animated: true) }
            let point = tap.location(in: pictureView)
            let size = CGSize(width: bounds.width / Zoom.close, height: bounds.height / Zoom.close)
            zoom(
                to: CGRect(
                    x: point.x - size.width / 2, y: point.y - size.height / 2,
                    width: size.width, height: size.height
                ),
                animated: true
            )
        }
    }
#else
    /// A picture shown whole, to be pinched, double-clicked, zoomed with a mouse's wheel and
    /// moved about.
    struct ZoomablePicture: NSViewRepresentable {
        let picture: CGImage
        @Binding var zoom: CGFloat

        func makeNSView(context: Context) -> ZoomingView { ZoomingView() }

        func updateNSView(_ view: ZoomingView, context: Context) {
            view.picture = picture
            view.link.tell = { zoom = $0 }
            if view.link.isNew(zoom) { view.magnification = zoom }
        }
    }

    final class ZoomingView: NSScrollView {
        fileprivate let link = ZoomLink()
        private let pictureView = NSView()

        var picture: CGImage? {
            didSet { if picture !== oldValue { pictureView.layer?.contents = picture } }
        }

        init() {
            super.init(frame: .zero)
            drawsBackground = false
            hasHorizontalScroller = true
            hasVerticalScroller = true
            autohidesScrollers = true
            scrollerStyle = .overlay
            allowsMagnification = true
            minMagnification = 1
            maxMagnification = Zoom.greatest
            pictureView.wantsLayer = true
            pictureView.layer?.contentsGravity = .resizeAspect
            documentView = pictureView
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError() }

        override func layout() {
            super.layout()
            guard pictureView.frame.size != bounds.size else { return }
            magnification = 1
            pictureView.frame = CGRect(origin: .zero, size: bounds.size)
        }

        /// Called for every change of what shows, and so for every way to zoom.
        override func reflectScrolledClipView(_ clipView: NSClipView) {
            super.reflectScrolledClipView(clipView)
            link.viewChanged(to: magnification)
        }

        /// The wheel of a mouse zooms. Two fingers on a trackpad move the picture, as
        /// everywhere on the Mac, and pinch it.
        override func scrollWheel(with event: NSEvent) {
            guard !event.hasPreciseScrollingDeltas else { return super.scrollWheel(with: event) }
            zoom(to: magnification * pow(1.15, event.scrollingDeltaY), at: event)
        }

        override func mouseDown(with event: NSEvent) {
            guard event.clickCount == 2 else { return }
            zoom(to: magnification == 1 ? Zoom.close : 1, at: event)
        }

        override func mouseDragged(with event: NSEvent) {
            var origin = contentView.bounds.origin
            origin.x -= event.deltaX / magnification
            origin.y += event.deltaY / magnification
            let place = CGRect(origin: origin, size: contentView.bounds.size)
            contentView.scroll(to: contentView.constrainBoundsRect(place).origin)
            reflectScrolledClipView(contentView)
        }

        private func zoom(to scale: CGFloat, at event: NSEvent) {
            setMagnification(
                min(max(scale, minMagnification), maxMagnification),
                centeredAt: pictureView.convert(event.locationInWindow, from: nil)
            )
        }
    }
#endif

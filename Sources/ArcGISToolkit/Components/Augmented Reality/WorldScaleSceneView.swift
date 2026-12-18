// Copyright 2024 Esri
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//   https://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.

#if os(iOS)
import ArcGIS
import ARKit
import Combine
import SwiftUI

/// A scene view that provides an augmented reality world scale experience.
/// - Since: 300.1
@available(macCatalyst, unavailable)
@available(visionOS, unavailable)
public struct WorldScaleSceneView<Provider: WorldTrackingProvider>: View {
    /// Contextual information about the state of the world-scale AR scene.
    ///
    /// This context is provided to camera feed builders so they can access
    /// calibration, scene, tracking provider, interface orientation, and
    /// localization state. Orientation, calibration UI, and coaching UI
    /// properties reflect the current scene state even in a retained context.
    /// - Since: 300.1
    public struct Context {
        /// The current calibration applied to the AR experience.
        public let calibration: Calibration
        /// A proxy for interacting with the underlying scene view.
        public let sceneView: SceneViewProxy
        /// The current interface orientation, initially defaulting to portrait.
        public var interfaceOrientation: InterfaceOrientation { interfaceOrientationBinding.wrappedValue }
        /// The active world tracking provider.
        public let provider: Provider
        /// The camera controller used to position the scene camera.
        public let cameraController: TransformationMatrixCameraController
        /// A Boolean value indicating whether calibration UI is currently
        /// shown.
        public var isCalibrating: Bool { isCalibratingBinding.wrappedValue }
        /// A Boolean value indicating whether coaching UI is currently
        /// active.
        public var isCoaching: Bool { isCoachingBinding.wrappedValue }
        private let interfaceOrientationBinding: Binding<InterfaceOrientation>
        private let isCalibratingBinding: Binding<Bool>
        private let isCoachingBinding: Binding<Bool>
        /// A Boolean value indicating whether world tracking is localized.
        @Binding public var isLocalized: Bool
        /// The transform offset established at the current localization.
        @Binding private var localizationOffset: TransformationMatrix?
        /// The geographic camera at the current localization.
        @Binding private var localizationOrigin: Camera?
        
        /// Creates a context for the current world-scale scene state.
        /// - Parameters:
        ///   - calibration: The calibration applied to the AR experience.
        ///   - sceneView: The proxy for interacting with the scene view.
        ///   - interfaceOrientation: The current interface orientation.
        ///   - provider: The active world-tracking provider.
        ///   - cameraController: The controller used to position the scene camera.
        ///   - isCalibrating: Whether calibration UI is shown.
        ///   - isCoaching: Whether coaching UI is active.
        ///   - isLocalized: The binding for localization state.
        ///   - localizationOffset: The binding for the localization transform.
        ///   - localizationOrigin: The binding for the localization origin camera.
        init(
            calibration: Calibration,
            sceneView: SceneViewProxy,
            interfaceOrientation: Binding<InterfaceOrientation>,
            provider: Provider,
            cameraController: TransformationMatrixCameraController,
            isCalibrating: Binding<Bool>,
            isCoaching: Binding<Bool>,
            isLocalized: Binding<Bool>,
            localizationOffset: Binding<TransformationMatrix?>,
            localizationOrigin: Binding<Camera?>
        ) {
            self.calibration = calibration
            self.sceneView = sceneView
            self.interfaceOrientationBinding = interfaceOrientation
            self.provider = provider
            self.cameraController = cameraController
            self.isCalibratingBinding = isCalibrating
            self.isCoachingBinding = isCoaching
            _isLocalized = isLocalized
            _localizationOffset = localizationOffset
            _localizationOrigin = localizationOrigin
        }
        
    }
    
    /// The various ways that a world-tracking provider and camera feed can be
    /// supplied.
    private enum ProviderSource {
        /// A built-in Apple world-tracking provider with the given tracking mode.
        case `default`(mode: AppleWorldTracking.Mode)
        /// A caller-supplied world-tracking provider and camera feed view
        /// builder.
        case custom(Provider, cameraFeedView: (Context) -> Provider.CameraFeedView)
    }
    
    /// The source that determines which world-tracking provider is used.
    private let providerSource: ProviderSource
    /// The closure that builds the scene view.
    private let sceneViewBuilder: (SceneViewProxy) -> SceneView
    
    /// The state object that owns the default Apple world-tracking provider.
    @StateObject private var defaultProviderStore = WorldScaleDefaultProviderStore(mode: .worldTracking)
    
    /// The world tracking provider for this view.
    ///
    /// This is either the custom provider supplied by the caller or a default
    /// Apple world-tracking provider.
    var provider: Provider {
        if case let .custom(provider, cameraFeedView: _) = providerSource {
            provider
        } else {
            defaultProviderStore.provider as! Provider
        }
    }
    
    /// The tracking mode for this view or `nil` if using a custom provider.
    var trackingMode: AppleWorldTracking.Mode? {
        guard case let .default(mode) = providerSource else { return nil }
        return mode
    }
    
    /// Builds the camera feed view for the provider of this view.
    /// - Parameter sceneView: The proxy for the overlaid scene view.
    /// - Returns: The camera feed view associated with the provider.
    func cameraFeedView(sceneView: SceneViewProxy) -> Provider.CameraFeedView {
        if case let .custom(_, cameraFeedView: cameraFeedView) = providerSource {
            let context = Context(
                calibration: calibration,
                sceneView: sceneView,
                interfaceOrientation: $interfaceOrientation,
                provider: provider,
                cameraController: cameraController,
                isCalibrating: calibrationPresentation,
                isCoaching: $isCoaching,
                isLocalized: $isLocalized,
                localizationOffset: $localizationOffset,
                localizationOrigin: $localizationOrigin
            )
            return cameraFeedView(context)
        } else {
            let context = WorldScaleSceneView<AppleWorldTracking>.Context(
                calibration: calibration,
                sceneView: sceneView,
                interfaceOrientation: $interfaceOrientation,
                provider: defaultProviderStore.provider,
                cameraController: cameraController,
                isCalibrating: calibrationPresentation,
                isCoaching: $isCoaching,
                isLocalized: $isLocalized,
                localizationOffset: $localizationOffset,
                localizationOrigin: $localizationOrigin
            )
            return AppleWorldTrackingCameraFeedView(context: context)
                .onCameraTrackingStateChanged { newTrackingState in
                    onCameraTrackingStateChangedAction?(newTrackingState)
                }
                .onGeoTrackingStatusChanged { newTrackingStatus in
                    onGeoTrackingStatusChangedAction?(newTrackingStatus)
                } as! Provider.CameraFeedView
        }
    }
    
    /// The alignment of the calibration button.
    private(set) var calibrationButtonAlignment: Alignment = .bottom
    /// An explicit visibility choice for the built-in calibration button.
    private var calibrationButtonHiddenOverride: Bool?
    /// Whether the built-in calibration button is hidden.
    var isBuiltInCalibrationButtonHidden: Bool {
        calibrationButtonHiddenOverride ?? (externalCalibrationPresentation != nil)
    }
    /// An optional binding that controls presentation of the calibration view.
    private var externalCalibrationPresentation: Binding<Bool>?
    /// The clipping distance of the scene view.
    private(set) var clippingDistance: Double?
    
    /// The closure to call upon a single tap.
    private var onSingleTapGestureAction: ((CGPoint, Point?) -> Void)? = nil
    /// The closure to perform when the `isCalibrating` property has changed.
    private var onCalibratingChangedAction: ((Bool) -> Void)?
    /// The closure to perform when the camera tracking state changes.
    private var onCameraTrackingStateChangedAction: ((ARCamera.TrackingState) -> Void)?
    /// The closure to perform when the geo tracking status changes.
    private var onGeoTrackingStatusChangedAction: ((ARGeoTrackingStatus) -> Void)?
    
    /// The calibration currently applied to the AR experience.
    @State private var calibration = Calibration()
    /// A Boolean value that indicates if the user is calibrating.
    @State private var isCalibrating = false
    /// Uses the caller's presentation state, or the built-in state when none is supplied.
    var calibrationPresentation: Binding<Bool> {
        externalCalibrationPresentation ?? $isCalibrating
    }
    /// A Boolean value that indicates whether the coaching overlay view is
    /// active.
    @State private var isCoaching = false
    /// A Boolean value that indicates whether world tracking is localized.
    @State private var isLocalized = false
    /// The current camera of the scene view.
    @State private var currentCamera: Camera?
    /// The current interface orientation used by the camera feed.
    @State private var interfaceOrientation: InterfaceOrientation = .portrait
    /// The offset applied to subsequent `ARCamera` poses.
    @State private var localizationOffset: TransformationMatrix?
    /// The geographic camera at the current localization.
    @State private var localizationOrigin: Camera?
    /// The camera controller for this scene view.
    @State private var cameraController = TransformationMatrixCameraController()
    
    /// Creates an instance with the given world tracking provider and scene
    /// view builder.
    /// - Parameters:
    ///   - provider: The world tracking provider to use.
    ///   - cameraFeedView: A closure that returns the camera feed view for the
    ///   provider.
    ///   - sceneView: A closure that builds the scene view. The provided scene
    ///   view will be modified as necessary for viewing in augmented reality.
    /// - Since: 300.1
    public init(
        provider: Provider,
        cameraFeedView: @escaping (_ context: Context) -> Provider.CameraFeedView,
        sceneView: @escaping (_ sceneView: SceneViewProxy) -> SceneView
    ) {
        self.providerSource = .custom(provider, cameraFeedView: cameraFeedView)
        self.sceneViewBuilder = sceneView
    }
    
    public var body: some View {
        SceneViewReader { sceneView in
            ZStack {
                cameraFeedView(sceneView: sceneView)
                    .environment(CameraWrapper(currentCamera))
                sceneViewBuilder(sceneView)
                    .cameraController(cameraController)
                    .attributionBarHidden(true)
                    .spaceEffect(.transparent)
                    .atmosphereEffect(.off)
                    .interactiveNavigationDisabled(true)
                    .onCameraChanged { newCamera in
                        currentCamera = newCamera
                    }
                    .opacity(isLocalized ? 1 : 0)
            }
            .overlay {
                ARCoachingOverlay(goal: .geoTracking)
                    .sessionProvider(provider.arSessionProvider)
                    .onCoachingOverlayActivate { _ in
                        isCoaching = true
                    }
                    .onCoachingOverlayDeactivate { _ in
                        isCoaching = false
                    }
                    .onCoachingOverlayRequestSessionReset { _ in
                        localizationOffset = nil
                        localizationOrigin = nil
                        isLocalized = false
                        provider.reset()
                    }
                    .ignoresSafeArea()
            }
        }
        .observingInterfaceOrientation($interfaceOrientation)
        .task {
            await provider.start()
        }
        .onDisappear {
            provider.stop()
        }
        .onChange(of: trackingMode, initial: true) { _, newMode in
            guard let newMode else { return }
            defaultProviderStore.provider.mode = newMode
        }
        .onChange(of: calibration.totalHeadingCorrection) { _, _ in
            applyCalibration()
        }
        .onChange(of: calibration.totalElevationCorrection) { _, _ in
            applyCalibration()
        }
        .onChange(of: clippingDistance, initial: true) {
            cameraController.clippingDistance = clippingDistance
        }
        .ignoresSafeArea(.container, edges: [.horizontal, .bottom])
        .overlay(alignment: calibrationButtonAlignment) {
            if !isBuiltInCalibrationButtonHidden && !calibrationPresentation.wrappedValue {
                Button {
                    withAnimation {
                        calibrationPresentation.wrappedValue = true
                    }
                } label: {
                    Text(
                        "Calibrate",
                        bundle: .toolkitModule,
                        comment: "A label for a button to show the calibration view."
                    )
                    .padding()
                }
                .background(.regularMaterial)
                .clipShape(.rect(cornerRadius: 10))
                .disabled(!isLocalized)
                .padding()
                .padding(.vertical)
            }
        }
        .overlay(alignment: .bottom) {
            if calibrationPresentation.wrappedValue {
                CalibrationView(calibration: calibration, isPresented: calibrationPresentation)
                    .padding(.bottom)
            }
        }
        .animation(.default.speed(0.25), value: isLocalized)
        .onChange(of: calibrationPresentation.wrappedValue) { _, isCalibrating in
            onCalibratingChangedAction?(isCalibrating)
        }
        .onTapGesture { tapPoint in
            let scenePoint = arScreenToLocation(screenPoint: tapPoint)
            onSingleTapGestureAction?(tapPoint, scenePoint)
        }
    }
}

@available(macCatalyst, unavailable)
@available(visionOS, unavailable)
extension WorldScaleSceneView.Context {
    /// Applies the pose and lens intrinsics from an `ARCamera` relative to
    /// the localized origin.
    ///
    /// After localization, call this for frames that do not provide a new
    /// geographic localization. This preserves the existing geographic
    /// origin and alignment; it does not establish localization.
    /// Each localization method also updates the camera, so you do not
    /// need to call this separately for the same frame.
    /// - Parameter camera: The current AR camera.
    /// - Since: 300.3
    public func updateCamera(from camera: ARCamera) {
        cameraController.transformationMatrix = camera.sceneCameraTransform(
            for: interfaceOrientation,
            originOffset: localizationOffset
        )
        sceneView.setFieldOfView(
            for: camera,
            orientation: interfaceOrientation
        )
    }

    /// Returns the pitch and roll of an AR camera for the current interface
    /// orientation.
    /// - Parameter camera: The AR camera to convert.
    /// - Returns: The pitch and roll in degrees using ArcGIS camera conventions.
    /// - Since: 300.3
    public func pitchAndRoll(
        for camera: ARCamera
    ) -> (pitch: Double, roll: Double) {
        camera.pitchAndRoll(for: interfaceOrientation)
    }

    /// Establishes or refreshes the geographic origin using a point and
    /// marks the scene as localized.
    ///
    /// Use this overload when the provider supplies a geographic position
    /// and heading for the supplied AR camera. Pitch and roll are derived
    /// from that camera, adjusted for the interface orientation.
    ///
    /// Call this when a new geographic localization is available, including
    /// on every frame if the provider continuously supplies updated
    /// localizations. Each call replaces the previous alignment and updates
    /// the camera. For frames without a new geographic localization, use
    /// ``updateCamera(from:)``.
    /// - Parameters:
    ///   - location: The point for the new origin.
    ///   - heading: The geographic heading, in degrees, for the new origin.
    ///   - camera: The current AR camera.
    /// - Since: 300.3
    public func localize(
        to location: Point,
        heading: Double,
        camera: ARCamera
    ) {
        let (pitch, roll) = pitchAndRoll(for: camera)
        let originCamera = Camera(
            location: location,
            heading: heading,
            pitch: pitch,
            roll: roll
        )
        localize(to: originCamera, with: camera)
    }

    /// Establishes or updates localization by treating the supplied
    /// `ARCamera` pose as the geographic origin. The scene derives the
    /// offset needed to place this pose at the origin and applies it to
    /// subsequent `ARCamera` poses.
    ///
    /// Call this again to update the origin. Each call replaces the
    /// previous localization without requiring a reset and updates the
    /// camera. For frames without a new geographic localization, use
    /// ``updateCamera(from:)``.
    ///
    /// Use this overload when the supplied `ARCamera`'s full pose is the
    /// pose you want at the geographic origin. Set `origin`'s heading,
    /// pitch, and roll to that pose, and pass the same `ARCamera` here.
    /// - Parameters:
    ///   - origin: The geographic camera at the localization origin.
    ///   - camera: The current AR camera.
    /// - Since: 300.3
    public func localize(
        to origin: Camera,
        with camera: ARCamera
    ) {
        let cameraTransform = camera.sceneCameraTransform(for: interfaceOrientation)
        let offset = TransformationMatrix.identity.subtracting(cameraTransform)
        localize(to: origin, offset: offset, with: camera)
    }

    /// Establishes a geographic origin and aligns AR tracking space to it
    /// using a provider-computed offset.
    ///
    /// Call this again to update the origin or localization transformation.
    /// Each call replaces the previous localization without requiring a reset.
    /// It also updates the camera. For frames without a new geographic
    /// localization, use ``updateCamera(from:)`` to retain the current alignment.
    ///
    /// Use this overload when the provider computes its own transform to
    /// align AR tracking space with `origin`, rather than deriving the
    /// alignment from the supplied `ARCamera`'s full pose.
    /// - Parameters:
    ///   - origin: The geographic camera at the localization origin.
    ///   - offset: The provider-computed transform that aligns AR tracking
    ///     space with the geographic origin. The view applies it to the
    ///     supplied `ARCamera` pose and to poses from subsequent frames.
    ///     The view applies its current calibration to the origin, not to
    ///     this offset.
    ///   - camera: The current AR camera. The scene applies the offset to
    ///     its pose and uses its lens intrinsics to set the field of view.
    ///     It can be from a later frame than the one used to resolve the
    ///     origin and compute the offset.
    /// - Since: 300.3
    public func localize(
        to origin: Camera,
        offset: TransformationMatrix,
        with camera: ARCamera
    ) {
        self.localizationOffset = offset
        setLocalizationOrigin(origin)
        updateCamera(from: camera)
        isLocalized = true
    }

    /// Clears the localization offset and marks the scene as not localized.
    /// - Since: 300.3
    public func resetLocalization() {
        localizationOffset = nil
        localizationOrigin = nil
        isLocalized = false
    }

    /// Stores the localization origin and applies the current calibration.
    /// - Parameter origin: The geographic camera at the localization origin.
    private func setLocalizationOrigin(_ origin: Camera) {
        localizationOrigin = origin
        cameraController.originCamera = origin.applying(calibration: calibration)
    }
}

@available(macCatalyst, unavailable)
@available(visionOS, unavailable)
public extension WorldScaleSceneView {
    /// Sets the visibility of the built-in calibration button.
    /// Overrides the default behavior of hiding the button when a presentation
    /// binding is supplied using ``calibrationViewPresented(_:)``.
    /// - Parameter hidden: Whether to hide the built-in calibration button.
    func calibrationViewHidden(_ hidden: Bool) -> Self {
        var copy = self
        copy.calibrationButtonHiddenOverride = hidden
        return copy
    }

    /// Binds the presentation of the calibration view to the given Boolean value.
    /// Use this modifier to present the calibration view with a custom button. The
    /// built-in calibration button is hidden by default when a binding is supplied.
    /// - Parameter isPresented: A binding that controls whether the calibration view is shown.
    func calibrationViewPresented(_ isPresented: Binding<Bool>) -> Self {
        var copy = self
        copy.externalCalibrationPresentation = isPresented
        return copy
    }
    
    /// Sets the alignment of the built-in calibration button.
    /// - Parameter alignment: The alignment for the calibration button.
    func calibrationButtonAlignment(_ alignment: Alignment) -> Self {
        var copy = self
        copy.calibrationButtonAlignment = alignment
        return copy
    }
    
    /// Sets the clipping distance around the camera. A value
    ///   of `nil` means that no data will be clipped.
    /// - Parameter clippingDistance: The distance in meters. A value of `nil`
    /// means that no data will be clipped.
    func clippingDistance(_ clippingDistance: Double?) -> Self {
        var copy = self
        copy.clippingDistance = clippingDistance
        return copy
    }
    
    /// Sets a closure to perform when calibration begins or ends.
    /// - Parameter action: The closure to perform when calibration begins or ends.
    func onCalibratingChanged(
        perform action: @escaping (_ newCalibrating: Bool) -> Void
    ) -> Self {
        var copy = self
        copy.onCalibratingChangedAction = action
        return copy
    }
    
    /// Sets a closure to perform when a single tap occurs on the view.
    /// - Parameter action: A closure that takes the screen point of the tap
    /// and the corresponding scene point if available.
    func onSingleTapGesture(
        perform action: @escaping (_ screenPoint: CGPoint, _ scenePoint: Point?) -> Void
    ) -> some View {
        var copy = self
        copy.onSingleTapGestureAction = action
        return copy
    }
}

@available(macCatalyst, unavailable)
@available(visionOS, unavailable)
public extension WorldScaleSceneView<AppleWorldTracking> /* Deprecated */ {
    /// The type of tracking configuration used by the view.
    @available(*, deprecated, renamed: "AppleWorldTracking.Mode", message: "Use 'AppleWorldTracking.Mode' instead.")
    typealias TrackingMode = AppleWorldTracking.Mode
    
    /// Creates a world scale scene view.
    /// - Parameters:
    ///   - clippingDistance: Determines the clipping distance in meters around
    ///   the camera. A value of `nil` means that no data will be clipped.
    ///   - trackingMode: The type of tracking configuration used by the AR
    ///   view.
    ///   - sceneViewBuilder: A closure that builds the scene view to be
    ///   overlayed on top of the augmented reality video feed.
    /// - Note: The provided scene view will have certain properties
    /// overridden in order to be effectively viewed in augmented reality.
    /// Properties such as the camera controller, and view drawing mode.
    /// Changing the tracking mode updates the default provider.
    @available(*, deprecated, message: "Use 'init(provider:cameraFeedView:sceneView:)' instead.")
    init(
        clippingDistance: Double? = nil,
        trackingMode: TrackingMode = .worldTracking,
        sceneViewBuilder: @escaping (SceneViewProxy) -> SceneView
    ) where Provider == AppleWorldTracking {
        self.providerSource = .default(mode: trackingMode)
        _defaultProviderStore = StateObject(wrappedValue: WorldScaleDefaultProviderStore(mode: trackingMode))
        self.clippingDistance = clippingDistance
        self.sceneViewBuilder = sceneViewBuilder
    }
    
    /// Sets a closure to perform when the camera tracking state changes.
    /// - Parameter action: The closure to call when the camera tracking state
    /// has changed.
    @available(*, deprecated, message: "Use 'AppleWorldTrackingCameraFeedView.onCameraTrackingStateChanged(perform:)' instead.")
    func onCameraTrackingStateChanged(
        perform action: @escaping (_ cameraTrackingState: ARCamera.TrackingState) -> Void
    ) -> Self {
        var copy = self
        copy.onCameraTrackingStateChangedAction = action
        return copy
    }
    
    /// Sets a closure to perform when the geo tracking status changes.
    /// - Parameter action: The closure to call when the geo tracking status has
    /// changed.
    @available(*, deprecated, message: "Use 'AppleWorldTrackingCameraFeedView.onGeoTrackingStatusChanged(perform:)' instead.")
    func onGeoTrackingStatusChanged(
        perform action: @escaping (_ geoTrackingStatus: ARGeoTrackingStatus) -> Void
    ) -> Self {
        var copy = self
        copy.onGeoTrackingStatusChangedAction = action
        return copy
    }
}

@available(macCatalyst, unavailable)
@available(visionOS, unavailable)
private extension WorldScaleSceneView {
    /// Determines the scene point for the given screen point.
    ///
    /// If the raycast fails due to certain reasons, this method returns `nil`.
    /// - Parameter screenPoint: The point in screen's coordinate space.
    /// - Returns: The scene point corresponding to screen point.
    func arScreenToLocation(screenPoint: CGPoint) -> Point? {
        // Use the 'raycast' method to get the matrix of 'screenPoint'.
        guard let localOffsetMatrix = provider.arSessionProvider.arView.raycast(
            from: screenPoint,
            allowing: .estimatedPlane
        ) else {
            return nil
        }
        let localizedOffsetMatrix = localizationOffset
            .map { $0.adding(localOffsetMatrix)} ?? localOffsetMatrix
        let originTransformationMatrix = cameraController.originCamera.transformationMatrix
        let scenePointMatrix = originTransformationMatrix.adding(localizedOffsetMatrix)
        // Create a camera from transformationMatrix and return its location.
        return Camera(transformationMatrix: scenePointMatrix).location
    }
    
    /// Reapplies the current calibration to the stored localization origin.
    func applyCalibration() {
        guard isLocalized, let localizationOrigin else { return }
        cameraController.originCamera = localizationOrigin.applying(calibration: calibration)
    }
}

@available(macCatalyst, unavailable)
@available(visionOS, unavailable)
private extension Camera {
    /// Returns this camera adjusted by the supplied calibration.
    /// - Parameter calibration: The calibration corrections to apply.
    func applying(calibration: Calibration) -> Camera {
        rotatedTo(
            heading: heading + calibration.totalHeadingCorrection,
            pitch: pitch,
            roll: roll
        )
        .elevated(by: calibration.totalElevationCorrection)
    }
}

@available(macCatalyst, unavailable)
@available(visionOS, unavailable)
extension ARCamera {
    /// Returns pitch and roll values for an ArcGIS camera, adjusted for an
    /// interface orientation.
    /// - Parameter orientation: The interface orientation used to interpret the camera transform.
    /// - Returns: The pitch and roll in degrees using ArcGIS camera conventions.
    /// - Since: 300.3
    func pitchAndRoll(
        for orientation: InterfaceOrientation
    ) -> (pitch: Double, roll: Double) {
        let transform = interfaceOrientedTransform(for: orientation)
        let forward = SIMD3<Double>(
            x: -Double(transform.columns.2.x),
            y: -Double(transform.columns.2.y),
            z: -Double(transform.columns.2.z)
        )
        let pitch = atan2(
            forward.y,
            hypot(forward.x, forward.z)
        ) * 180 / .pi + 90
        let roll = atan2(
            Double(transform.columns.0.y),
            Double(transform.columns.1.y)
        ) * 180 / .pi + 90
        return (pitch, roll)
    }
    
    /// Returns the camera transform adjusted for the current interface orientation.
    private func interfaceOrientedTransform(
        for orientation: InterfaceOrientation
    ) -> simd_float4x4 {
        let angle: Float? = switch orientation {
        case .landscapeLeft:
            -.pi / 2
        case .landscapeRight:
            .pi / 2
        case .portraitUpsideDown:
            .pi
        default:
            nil
        }
        guard let angle else { return transform }
        let rotation = simd_quatf(
            angle: angle,
            axis: SIMD3<Float>(0, 0, 1)
        )
        return simd_mul(transform, simd_float4x4(rotation))
    }
}

/// A store for the default Apple world-tracking provider.
///
/// This is necessary to store the provider as a state object, ensuring that
/// it is only created once.
@available(macCatalyst, unavailable)
@available(visionOS, unavailable)
@MainActor private final class WorldScaleDefaultProviderStore: ObservableObject {
    /// The default provider instance.
    let provider: AppleWorldTracking
    
    init(mode: AppleWorldTracking.Mode) {
        provider = AppleWorldTracking(mode: mode)
    }
}
#endif

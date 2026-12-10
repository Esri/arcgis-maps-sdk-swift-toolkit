// Copyright 2026 Esri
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
import Foundation
import SwiftUI

/// The camera scene view corresponding to `AppleWorldTracking`.
/// - Since: 300.1
@available(macCatalyst, unavailable)
@available(visionOS, unavailable)
public struct AppleWorldTrackingCameraFeedView: View {
    /// Shared world-scale context used to read provider state and update the
    /// scene.
    let context: WorldScaleSceneView<AppleWorldTracking>.Context
    
    /// The closure to perform when the camera tracking state changes.
    private var onCameraTrackingStateChangedAction: ((ARCamera.TrackingState) -> Void)?
    /// The closure to perform when the geo tracking status changes.
    private var onGeoTrackingStatusChangedAction: ((ARGeoTrackingStatus) -> Void)?
    
    @Environment(CameraWrapper.self) private var currentCameraWrapper
    
    /// The handler that processes camera and tracking updates for the active
    /// tracking mode.
    @State private var feedHandler: (any AppleCameraFeedHandler)?
    
    /// Creates a camera feed view for the specified world-scale context.
    /// - Parameter context: The context used to access provider state and
    /// update scene localization.
    public init(context: WorldScaleSceneView<AppleWorldTracking>.Context) {
        self.context = context
    }
    
    public var body: some View {
        SwiftUIARView(sessionProvider: context.provider.arSessionProvider)
            .onDidUpdateFrame { _, frame in
                handler().handleFrame(
                    frame.camera,
                    sceneCamera: currentCameraWrapper.camera
                )
            }
            .onDidChangeGeoTrackingStatus { _, status in
                let isGeoTrackingActive = context.provider.isGeoTrackingActive
                guard isGeoTrackingActive else { return }
                handler().handleGeoTrackingStatus(status)
                onGeoTrackingStatusChangedAction?(status)
            }
            .onCameraDidChangeTrackingState { _, newTrackingState in
                onCameraTrackingStateChangedAction?(newTrackingState)
            }
            .task {
                for await location in context.provider.dataSource.locations {
                    handler().updateLocation(
                        location,
                        sceneCamera: currentCameraWrapper.camera
                    )
                }
            }
            .task(id: context.provider.isGeoTrackingActive) {
                guard context.provider.isGeoTrackingActive else { return }
                for await heading in context.provider.dataSource.headings {
                    handler().updateHeading(heading)
                }
            }
            .onChange(of: context.provider.mode) { _, _ in
                context.resetLocalization()
                context.provider.reconfigureARSessionForModeChange()
            }
            .onChange(
                of: context.provider.isGeoTrackingActive,
                initial: true
            ) { oldValue, isGeoTrackingActive in
                if oldValue != isGeoTrackingActive {
                    context.resetLocalization()
                }
            }
    }
    
    /// Returns the handler for the provider's current tracking mode, creating it if needed.
    /// Callbacks may arrive before the initial mode observer runs. Creating the
    /// handler on demand avoids dropping an initial geo-tracking status, which
    /// could otherwise leave the scene unlocalized.
    /// - Returns: The handler for the current tracking mode.
    private func handler() -> any AppleCameraFeedHandler {
        let isGeoTrackingActive = context.provider.isGeoTrackingActive
        if let feedHandler,
           (feedHandler is GeoTrackingCameraFeedHandler) == isGeoTrackingActive {
            return feedHandler
        }
        let handler = Self.makeHandler(
            context: context,
            isGeoTrackingActive: isGeoTrackingActive
        )
        feedHandler = handler
        return handler
    }

    /// Creates the feed handler for the active tracking mode.
    private static func makeHandler(
        context: WorldScaleSceneView<AppleWorldTracking>.Context,
        isGeoTrackingActive: Bool
    ) -> any AppleCameraFeedHandler {
        if isGeoTrackingActive {
            GeoTrackingCameraFeedHandler(context: context)
        } else {
            WorldTrackingCameraFeedHandler(context: context)
        }
    }
}

@available(macCatalyst, unavailable)
@available(visionOS, unavailable)
public extension AppleWorldTrackingCameraFeedView {
    /// Sets a closure to perform when the camera tracking state changes.
    /// - Parameter action: The closure to perform when the camera tracking
    /// state has changed.
    func onCameraTrackingStateChanged(
        perform action: @escaping (_ cameraTrackingState: ARCamera.TrackingState) -> Void
    ) -> Self {
        var copy = self
        copy.onCameraTrackingStateChangedAction = action
        return copy
    }
    
    /// Sets a closure to perform when the geo tracking status changes.
    /// - Parameter action: The closure to perform when the geo tracking status
    /// has changed.
    func onGeoTrackingStatusChanged(
        perform action: @escaping (
            _ geoTrackingStatus: ARGeoTrackingStatus
        ) -> Void
    ) -> Self {
        var copy = self
        copy.onGeoTrackingStatusChangedAction = action
        return copy
    }
}

@available(macCatalyst, unavailable)
@available(visionOS, unavailable)
extension ARCamera {
    /// The compass heading represented by this camera.
    /// - Returns: The camera heading in degrees in the range [0, 360).
    var geographicHeading: Double {
        let degrees = geographicYaw * 180 / .pi
        let normalized = degrees.truncatingRemainder(dividingBy: 360)
        return normalized < 0 ? normalized + 360 : normalized
    }
    
    /// The yaw of this camera in radians in compass-aligned AR world space.
    private var geographicYaw: Double {
        atan2(
            Double(-transform.columns.2.x),
            Double(transform.columns.2.z)
        )
    }
}
#endif

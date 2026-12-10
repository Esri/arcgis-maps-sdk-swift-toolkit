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

import ArcGIS
import ArcGISToolkit
import ARCore
import ARCoreGeospatial
import ARKit
import RealityKit
import SwiftUI

/// Displays the AR camera feed and updates world-scale camera state using
/// Google geospatial tracking.
struct CustomWorldTrackingCameraFeedView: View {
    /// Shared world-scale context used to read provider state and update the
    /// scene.
    let context: WorldScaleSceneView<CustomWorldTracking>.Context
    
    /// Creates an instance using the provided world-scale scene context.
    /// - Parameter context: The world-scale scene context backing this view.
    init(context: WorldScaleSceneView<CustomWorldTracking>.Context) {
        self.context = context
    }
    
    /// The closure to perform when the camera tracking state changes.
    private var onCameraTrackingStateChangedAction: ((ARCamera.TrackingState) -> Void)?
    
    /// A Boolean value indicating whether streetscape geometry is enabled.
    private var streetscapeGeometryEnabled = false
    
    var body: some View {
        SwiftUIARView(sessionProvider: context.provider.arSessionProvider)
            .onDidUpdateFrame { _, frame in
                guard let garFrame = try? context.provider.garSession.update(frame),
                      let earth = garFrame.earth else {
                    return
                }
                
                let isTracking = earth.trackingState == .tracking
                if !isTracking && context.isLocalized {
                    context.resetLocalization()
                }
                guard isTracking else { return }
                
                let camera = frame.camera
                guard let geospatialTransform = earth.cameraGeospatialTransform,
                      let originLocation = geospatialTransform.projectedLocation else {
                    return
                }
                context.localize(
                    to: originLocation,
                    heading: geospatialTransform.geographicHeading,
                    camera: camera
                )
                
                if streetscapeGeometryEnabled {
                    updateStreetscapeGeometry(using: garFrame.streetscapeGeometries ?? [])
                }
            }
            .onCameraDidChangeTrackingState { _, trackingState in
                onCameraTrackingStateChangedAction?(trackingState)
            }
            .onChange(of: streetscapeGeometryEnabled) { _, newEnabled in
                guard !newEnabled else { return }
                context.provider.removeStreetscapeGeometry()
            }
    }
}

extension CustomWorldTrackingCameraFeedView {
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
    
    /// Sets a closure to perform when the streetscape geometry enabled value
    /// changes.
    /// - Parameter enabled: A Boolean value that indicates whether the
    /// streetscape geometry is enabled.
    func streetscapeGeometryEnabled(_ enabled: Bool) -> Self {
        var copy = self
        copy.streetscapeGeometryEnabled = enabled
        return copy
    }
}

private extension CustomWorldTrackingCameraFeedView {
    /// Synchronizes the provider's streetscape geometry models with the latest
    /// ARCore streetscape geometry collection.
    ///
    /// Existing models are updated in place, new models are created and
    /// attached to the world origin when possible, and models that have
    /// stopped tracking are removed. When a geometry is present but not
    /// actively tracking, its model remains in the scene graph but is hidden.
    /// If ARCore reports no streetscape geometries, all existing streetscape
    /// geometry is removed from the provider.
    /// - Parameter geometries: The latest streetscape geometries reported by
    ///   the current ARCore frame.
    func updateStreetscapeGeometry(using geometries: [GARStreetscapeGeometry]) {
        if !geometries.isEmpty {
            for geometry in geometries {
                var model: ModelEntity
                if let existingModel = context.provider.streetscapeGeometryModels[geometry.identifier] {
                    model = existingModel
                } else if let newModel = CustomWorldTracking.makeStreetscapeGeometryModel(geometry: geometry) {
                    context.provider.streetscapeGeometryModels[geometry.identifier] = newModel
                    newModel.setParent(context.provider.worldOrigin)
                    model = newModel
                } else {
                    continue
                }
                
                model.transform = Transform(matrix: geometry.meshTransform)
                
                if geometry.trackingState == .stopped {
                    // Remove geometries that permanently stopped tracking.
                    context.provider.streetscapeGeometryModels.removeValue(forKey: geometry.identifier)
                    model.removeFromParent()
                } else {
                    // Hide geometries if not actively tracking.
                    model.isEnabled = (geometry.trackingState == .tracking)
                }
            }
        } else {
            context.provider.removeStreetscapeGeometry()
        }
    }
}

private extension GARGeospatialTransform {
    /// Projects the ARCore geospatial position to WGS 84.
    var projectedLocation: Point? {
        let fromSpatialReference = SpatialReference.wgs84(verticalWKID: WKID(115700)!)!
        let toSpatialReference = SpatialReference.wgs84(verticalWKID: WKID(5773)!)!
        
        let point = Point(
            x: coordinate.longitude,
            y: coordinate.latitude,
            z: altitude,
            spatialReference: fromSpatialReference
        )
        
        return GeometryEngine.project(point, into: toSpatialReference)
    }
    
    /// The compass heading represented by the ARCore orientation.
    var geographicHeading: Double {
        let q = eastUpSouthQTarget
        let forwardTarget = SIMD3<Float>(0, 0, -1)
        let forwardEUS = q.act(forwardTarget)
        let headingRad = atan2(
            Double(forwardEUS.x),
            Double(-forwardEUS.z)
        )
        let degrees = headingRad * 180.0 / .pi
        let normalized = degrees.truncatingRemainder(dividingBy: 360)
        return normalized < 0 ? normalized + 360 : normalized
    }
}

extension SpatialReference {
    static func wgs84(verticalWKID: WKID) -> SpatialReference? {
        SpatialReference(wkid: .wgs84, verticalWKID: verticalWKID)
    }
}

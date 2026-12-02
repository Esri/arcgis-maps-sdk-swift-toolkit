// Copyright 2023 Esri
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

public extension SceneViewProxy {
    /// Updates the scene view's camera using a supplied `ARCamera`.
    /// - Parameters:
    ///   - camera: The current AR camera.
    ///   - cameraController: The current camera controller assigned to the
    ///   scene view.
    ///   - orientation: The interface orientation.
    ///   - initialTransformation: A transform applied to the supplied
    ///     `ARCamera`'s pose before setting the scene camera.
    func updateCamera(
        camera: ARCamera,
        cameraController: TransformationMatrixCameraController,
        orientation: InterfaceOrientation,
        initialTransformation: TransformationMatrix? = nil
    ) {
        cameraController.transformationMatrix = camera.transformationMatrix(
            for: orientation,
            originOffset: initialTransformation
        )
    }
    
    /// Sets the field of view for the scene view's camera for a given augmented
    /// reality camera.
    /// - Parameters:
    ///   - camera: The current AR camera.
    ///   - orientation: The interface orientation.
    func setFieldOfView(for camera: ARCamera, orientation: InterfaceOrientation) {
        let intrinsics = camera.intrinsics
        let imageResolution = camera.imageResolution
        
        setFieldOfViewFromLensIntrinsics(
            xFocalLength: intrinsics[0][0],
            yFocalLength: intrinsics[1][1],
            xPrincipal: intrinsics[2][0],
            yPrincipal: intrinsics[2][1],
            xImageSize: Float(imageResolution.width),
            yImageSize: Float(imageResolution.height),
            interfaceOrientation: orientation
        )
    }
}

extension ARCamera {
    /// Creates a transformation matrix for this `ARCamera`'s pose.
    /// - Parameters:
    ///   - orientation: The interface orientation.
    ///   - originOffset: A transform applied to this `ARCamera`'s pose before
    ///     setting the scene camera.
    /// - Returns: The transformation for this `ARCamera`'s pose, including the
    ///   optional origin offset.
    func transformationMatrix(
        for orientation: InterfaceOrientation,
        originOffset: TransformationMatrix? = nil
    ) -> TransformationMatrix {
        let transform = transform(for: orientation)
        let quaternion = simd_quatf(transform)
        let cameraTransformation = TransformationMatrix.normalized(
            quaternionX: Double(quaternion.vector.x),
            quaternionY: Double(quaternion.vector.y),
            quaternionZ: Double(quaternion.vector.z),
            quaternionW: Double(quaternion.vector.w),
            translationX: Double(transform.columns.3.x),
            translationY: Double(transform.columns.3.y),
            translationZ: Double(transform.columns.3.z)
        )
        return originOffset.map { $0.adding(cameraTransformation) }
        ?? cameraTransformation
    }
    
    /// The transform rotated for a particular interface orientation.
    /// - Parameter orientation: The interface orientation that the transform is
    /// appropriate for.
    private func transform(for orientation: InterfaceOrientation) -> simd_float4x4 {
        switch orientation {
        case .portrait:
            // Rotate camera transform 90 degrees clockwise in the XY plane.
            return simd_float4x4(
                transform.columns.1,
                -transform.columns.0,
                transform.columns.2,
                transform.columns.3
            )
        case .landscapeLeft:
            // No rotation necessary.
            return transform
        case .landscapeRight:
            // Rotate 180.
            return simd_float4x4(
                -transform.columns.0,
                 -transform.columns.1,
                 transform.columns.2,
                 transform.columns.3
            )
        case .portraitUpsideDown:
            // Rotate 90 counter clockwise.
            return simd_float4x4(
                -transform.columns.1,
                 transform.columns.0,
                 transform.columns.2,
                 transform.columns.3
            )
        default:
            assertionFailure("Unrecognized interface orientation")
            return transform
        }
    }
}
#endif

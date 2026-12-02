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

/// A provider-resolved AR camera pose for a world-scale scene, defined relative
/// to a geographic origin camera.
///
/// - Note: The transform must use the coordinate and orientation convention
///   expected for the corresponding AR camera frame. The toolkit does not
///   apply interface-orientation corrections to it. Use
///   `ARCamera.pitchAndRoll(for:)` when deriving pitch and roll from an AR
///   camera.
/// - Since: 300.3
@available(macCatalyst, unavailable)
@available(visionOS, unavailable)
public struct WorldScaleCameraPose {
    /// The geographic camera at the pose's origin. The scene
    /// applies its current calibration when localizing.
    public let origin: Camera
    /// The AR camera pose for the frame being localized, expressed relative to
    /// the geographic origin camera.
    public let transform: TransformationMatrix

    /// Creates a world-scale camera pose.
    /// - Parameters:
    ///   - origin: The geographic camera at the pose's origin.
    ///     The scene applies its current calibration when localizing.
    ///   - transform: The AR camera pose for the frame being
    ///     localized, expressed relative to the geographic origin camera. Use
    ///     the identity transformation when the pose is at the origin.
    /// - Since: 300.3
    public init(
        origin: Camera,
        transform: TransformationMatrix = .identity
    ) {
        self.origin = origin
        self.transform = transform
    }
}
#endif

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
import simd

public extension TransformationMatrix {
    /// Creates a normalized transformation matrix from a rotation and translation.
    /// - Parameters:
    ///   - rotation: The rotation represented as a quaternion.
    ///   - translation: The translation vector.
    /// - Returns: The normalized transformation matrix.
    /// - Since: 300.3
    static func normalized(
        rotation: simd_quatf,
        translation: SIMD3<Float>
    ) -> TransformationMatrix {
        normalized(
            quaternionX: Double(rotation.vector.x),
            quaternionY: Double(rotation.vector.y),
            quaternionZ: Double(rotation.vector.z),
            quaternionW: Double(rotation.real),
            translationX: Double(translation.x),
            translationY: Double(translation.y),
            translationZ: Double(translation.z)
        )
    }
}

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

public extension SpatialReference {
    /// Creates a WGS84 spatial reference with a vertical coordinate system.
    /// - Parameter verticalWKID: The well-known ID of the vertical coordinate system.
    /// - Returns: The spatial reference, or `nil` if it cannot be created.
    /// - Since: 300.3
    static func wgs84(verticalWKID: WKID) -> SpatialReference? {
        SpatialReference(wkid: .wgs84, verticalWKID: verticalWKID)
    }
}

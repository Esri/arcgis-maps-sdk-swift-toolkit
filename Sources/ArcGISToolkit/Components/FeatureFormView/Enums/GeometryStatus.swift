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

public extension FeatureFormView {
    /// Describes the status of the geometry on a `FeatureForm`'s underlying feature.
    /// - Since: 300.3
    enum GeometryStatus {
        /// The feature's geometry is invalid.
        case invalid
        /// The feature's geometry is valid.
        case valid
    }
}

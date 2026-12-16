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
import Foundation
import Observation

internal import os

/// A view model for adding features using shared templates.
@MainActor
@Observable
final class FeatureAddingModel {
    /// The layer template groups from the map.
    private(set) var groups: [LayerTemplateGroup] = []
    /// The currently selected layer template.
    var selectedLayerTemplate: LayerTemplate?
    /// The form for the newly added feature.
    private(set) var featureForm: FeatureForm?
    /// The feature editor model that owns this model.
    private unowned let featureEditorModel: FeatureEditorModel
    
    /// Creates an instance with the given feature editor model.
    /// - Parameter featureEditorModel: A feature editor model.
    init(featureEditorModel: FeatureEditorModel) {
        self.featureEditorModel = featureEditorModel
    }
    
    /// Adds shared templates from all operational layers of the map to this
    /// model.
    /// - Parameter map: The map from whose operational layers the shared
    /// templates should be populated.
    func populateSharedTemplates(from map: Map?) async throws {
        if let map {
            try await map.load()
            groups = try await map.layerTemplateGroups
        } else {
            groups = []
        }
    }
    
    /// Stops adding features.
    func stop() {
        stopConstruction()
        if featureForm != nil {
            featureForm = nil
        }
        featureEditorModel.stopAddingFeatures()
    }
    
    // MARK: Geometry Construction
    
    /// The kinds of errors that can be thrown when geometry
    /// construction fails.
    enum GeometryConstructionError: Error {
        case templateUnavailable(any Error)
        case noSupportedTools
        case featureCreationFailed(any Error)
    }
    
    /// The possible states of geometry construction for the selected template.
    enum GeometryConstructionState: Equatable {
        case stopped
        case loading
        case editing
        case saving(Geometry)
        case cancelling
        case failed(GeometryConstructionError)
    }
    
    /// The state of geometry construction.
    private(set) var geometryConstructionState: GeometryConstructionState = .stopped
    
    /// The geometry editor model used for geometry editing.
    private var geometryEditorModel: GeometryEditorModel {
        featureEditorModel.geometryEditorModel
    }
    
    /// Starts geometry construction for a new feature using the given layer
    /// template.
    /// - Parameter layerTemplate: The template for the new feature.
    /// - Precondition: `geometryConstructionState == .stopped`
    func startConstruction(using layerTemplate: LayerTemplate) async {
        precondition(geometryConstructionState == .stopped)
        do throws(GeometryConstructionError) {
            if layerTemplate.featureTable.hasGeometry {
                geometryConstructionState = .loading
                
                let constructionToolKinds: [GeometryConstructionTool.Kind]
                do {
                    constructionToolKinds = try await layerTemplate.constructionToolKinds
                } catch {
                    throw .templateUnavailable(error)
                }
                
                if constructionToolKinds.isEmpty {
                    throw .noSupportedTools
                }
                
                let geometryEditorModel = featureEditorModel.geometryEditorModel
                
                let tools = constructionToolKinds.compactMap(FeatureEditorGeometryTool.init)
                let defaultConstructionTool = layerTemplate.defaultConstructionTool?.kind
                geometryEditorModel.setConstructionTools(
                    tools,
                    default: defaultConstructionTool
                        .flatMap(FeatureEditorGeometryTool.init)
                )
                
                let snapRules: SnapRules?
                do {
                    snapRules = try await layerTemplate.snapRules
                } catch {
                    snapRules = nil
                    Logger.featureEditor.error(
                        "Failed to create template snap rules: \(error.localizedDescription)"
                    )
                }
                geometryEditorModel.setSnapRules(snapRules)
                geometryEditorModel.start(withType: layerTemplate.featureTable.geometryType!)
                
                geometryConstructionState = .editing
            } else {
                featureForm = try await makeFeatureForm(layerTemplate: layerTemplate)
            }
        } catch {
            geometryConstructionState = .failed(error)
        }
    }
    
    /// Saves the constructed geometry.
    /// - Precondition: `geometryConstructionState == .editing`
    func saveConstructedGeometry() {
        precondition(geometryConstructionState == .editing)
        guard let geometry = geometryEditorModel.geometryEditor.geometry else {
            preconditionFailure("No constructed geometry to save")
        }
        geometryEditorModel.stop()
        geometryConstructionState = .saving(geometry)
    }
    
    /// Saves the constructed geometry to a feature form with the given layer
    /// template and returns the model to a stopped state.
    /// - Parameters:
    ///   - geometry: The geometry to save.
    ///   - layerTemplate: The layer template for the new feature.
    func finishSavingConstruction(
        _ geometry: Geometry,
        layerTemplate: LayerTemplate
    ) async {
        do {
            featureForm = try await makeFeatureForm(
                layerTemplate: layerTemplate,
                geometry: geometry
            )
            geometryConstructionState = .stopped
        } catch {
            geometryConstructionState = .failed(error)
        }
    }
    
    /// Cancels constructing a geometry.
    /// - Precondition: `geometryConstructionState == .editing`
    func cancelConstruction() {
        precondition(geometryConstructionState == .editing)
        geometryEditorModel.stop()
        geometryConstructionState = .cancelling
    }
    
    /// Returns the model to a stopped state.
    func stopConstruction() {
        guard geometryConstructionState != .stopped else { return }
        geometryConstructionState = .stopped
    }
}

private extension FeatureAddingModel {
    func makeFeatureForm(
        layerTemplate: LayerTemplate,
        geometry: Geometry? = nil
    ) async throws(GeometryConstructionError) -> FeatureForm {
        do {
            let featureSet = try await layerTemplate
                .makeFeatures(geometry: geometry)
            try await layerTemplate.sharedTemplate.source
                .addFeatures(using: featureSet)
            return FeatureForm(
                // A feature set will always have at least one feature.
                feature: featureSet.features.first!
            )
        } catch {
            throw .featureCreationFailed(error)
        }
    }
}

extension FeatureAddingModel.GeometryConstructionError: Equatable {
    static func == (lhs: Self, rhs: Self) -> Bool {
        return switch (lhs, rhs) {
        case (.noSupportedTools, .noSupportedTools):
            true
        case (.templateUnavailable(let lhsError), .templateUnavailable(let rhsError)),
            (.featureCreationFailed(let lhsError), .featureCreationFailed(let rhsError)):
            // Not perfect, but good enough. The state shouldn't ever go from
            // 'featureCreationFailed' to 'featureCreationFailed'.
            String(describing: lhsError) == String(describing: rhsError)
        default:
            false
        }
    }
}

private extension FeatureEditorGeometryTool {
    init?(kind: GeometryConstructionTool.Kind) {
        let tool: Self? = switch kind {
        case .circle: .circle
        case .ellipse: .shape(kind: .ellipse)
        case .line: .line
        case .multipoint: .multipoint
        case .point: .point
        case .polygon: .polygon
        case .rectangle: .shape(kind: .rectangle)
        case .streamingPolygon, .streamingPolyline: .streaming
        default: nil
        }
        guard let tool else { return nil }
        self = tool
    }
}

private extension Map {
    /// The layer template groups from the map's operational layers and tables.
    var layerTemplateGroups: [LayerTemplateGroup] {
        get async throws {
            /// A hashable shared template source.
            /// - Note: Needed because `SharedTemplateSource` is not hashable.
            struct HashableSharedTemplateSource: Hashable {
                /// The shared template source wrapped by this instance.
                let base: any SharedTemplateSource & Loadable
                
                /// Creates an instance with the given shared template source.
                init(_ base: any SharedTemplateSource & Loadable) {
                    self.base = base
                }
                
                static func == (lhs: Self, rhs: Self) -> Bool {
                    return lhs.base === rhs.base
                }
                
                func hash(into hasher: inout Hasher) {
                    hasher.combine(ObjectIdentifier(base))
                }
            }
            
            /// A dictionary of feature tables, keyed by service layer
            /// identifier, keyed by shared template source.
            ///
            /// This helps to:
            /// 1. Only query for templates once per source
            /// 2. Only include templates that are a part of the map.
            var featureTablesBySharedTemplateSource: [HashableSharedTemplateSource: [Int: ArcGISFeatureTable]] = [:]
            
            func addTable(_ table: ArcGISFeatureTable) async throws {
                try await table.load()
                
                guard table.isEditable,
                      table.canAddFeature,
                      let sharedTemplateSource = table.sharedTemplateSource else {
                    return
                }
                
                let key = HashableSharedTemplateSource(sharedTemplateSource)
                featureTablesBySharedTemplateSource[key, default: [:]][table.serviceLayerID] = table
            }
            
            func addTables(from layers: [Layer]) async throws {
                for layer in layers {
                    switch layer {
                    case let groupLayer as GroupLayer:
                        try await addTables(from: groupLayer.layers)
                    case let featureLayer as FeatureLayer:
                        if let featureTable = featureLayer.featureTable as? ArcGISFeatureTable {
                            try await addTable(featureTable)
                        }
                    default:
                        continue
                    }
                }
            }
            
            try await load()
            
            // Record all the feature table referenced by the map.
            
            try await addTables(from: operationalLayers)
            for case let table as ArcGISFeatureTable in tables {
                try await addTable(table)
            }
            
            // Iterate over referenced feature table, query for shared
            // templates, and create groups.
            
            var layerTemplateGroups: [LayerTemplateGroup] = []
            for (key, featureTablesByLayerID) in featureTablesBySharedTemplateSource {
                let sharedTemplateSource = key.base
                try await sharedTemplateSource.load()
                let parameters = SharedTemplateQueryParameters()
                parameters.addLayerIDs(featureTablesByLayerID.keys)
                let sharedTemplates: [Int : [SharedTemplate]]
                do {
                    sharedTemplates = try await sharedTemplateSource
                        .querySharedTemplates(using: parameters)
                } catch is InvalidArgumentError {
                    // Queries only feature templates if the source doesn't
                    // support shared templates.
                    parameters.sourceType = .layer
                    sharedTemplates = try await sharedTemplateSource
                        .querySharedTemplates(using: parameters)
                }
                for (layerID, sharedTemplates) in sharedTemplates {
                    guard let featureTable = featureTablesByLayerID[layerID] else { continue }
                    let group = LayerTemplateGroup(
                        name: featureTable.displayName,
                        layerTemplates: sharedTemplates.lazy
                            .map { .init(featureTable: featureTable, sharedTemplate: $0) }
                            .sorted(by: { $0.name < $1.name })
                    )
                    layerTemplateGroups.append(group)
                }
            }
            return layerTemplateGroups.sorted(by: { $0.name < $1.name })
        }
    }
}

private extension ArcGISFeatureTable {
    /// The shared template source for this table.
    var sharedTemplateSource: (any SharedTemplateSource & Loadable)? {
        return switch self {
        case let geodatabaseFeatureTable as GeodatabaseFeatureTable:
            geodatabaseFeatureTable.geodatabase
        case let serviceFeatureTable as ServiceFeatureTable:
            serviceFeatureTable.serviceGeodatabase
        default:
            nil
        }
    }
}

private extension LayerTemplate {
    /// The snap rules for this layer template.
    var snapRules: SnapRules? {
        get async throws {
            async let defaultValues = try await sharedTemplate.defaultValues
            async let utilityNetwork = try await featureTable.utilityNetwork
            
            guard let defaultValues = try await defaultValues,
                  let utilityNetwork = try await utilityNetwork else {
                return nil
            }
            
            return try await .rules(
                for: utilityNetwork,
                featureTable: featureTable,
                attributes: defaultValues
            )
        }
    }
}

private extension SharedTemplate {
    /// The default values for this shared template.
    var defaultValues: [String: any Sendable]? {
        get async throws {
            try await load()
            
            return switch definition {
            case let featureDefinition as FeatureTemplateDefinition:
                featureDefinition.defaultValues
            case let groupDefinition as GroupTemplateDefinition:
                try await groupDefinition.parts.first?.template.defaultValues
            default:
                nil
            }
        }
    }
}

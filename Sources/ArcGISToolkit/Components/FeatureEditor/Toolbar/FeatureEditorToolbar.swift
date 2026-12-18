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
import SwiftUI

/// A toolbar for the feature editor containing controls for performing common
/// geometry editor actions.
@available(visionOS, unavailable)
struct FeatureEditorToolbar: View {
    /// The spacing to apply between the controls in the stacks.
    /// This is hardcoded to match the system styling for toolbar groups on iOS.
    private var stackSpacing: Double { 20 }
    
    /// The model for the feature editor.
    @Environment(FeatureEditorModel.self) private var model
    
    /// A Boolean value indicating whether the discard edits alert is presented.
    @State private var discardEditsAlertIsPresented = false
    
    var body: some View {
        Group {
            switch model.state {
            case .adding where model.geometryEditorModel.isStarted:
                @Bindable var geometryEditorModel = model.geometryEditorModel
                
                adaptiveToolbar
                    .alert(
                        Text(
                            "Discard Edits?",
                            bundle: .toolkitModule,
                            comment: "A question asking if the user would like to discard their unsaved edits."
                        ),
                        isPresented: $discardEditsAlertIsPresented
                    ) {
                        Button.discard(action: model.featureAddingModel.cancelConstruction)
                    } message: {
                        Text(
                            "Geometry edits will be lost.",
                            bundle: .toolkitModule,
                            comment: """
                                A message explaining that unsaved geometry edits will be \ 
                                lost if the user dismisses geometry construction.
                                """
                        )
                    }
                    .sheet(isPresented: $geometryEditorModel.snapSettingsAreBeingModified) {
                        SnapSettingsView(settings: geometryEditorModel.geometryEditor.snapSettings)
                    }
            case .editing where model.geometryEditorModel.isStarted:
                adaptiveToolbar
            case .stopped where model.supportsAddingFeatures:
                Button(action: model.startAddingFeatures) {
                    Label(
                        LocalizedStringResource(
                            "Add Features",
                            bundle: .toolkit,
                            comment: "A label for a button to show a feature template picker."
                        ),
                        systemImage: "plus"
                    )
                    .featureEditorToolbarControlPadding()
                }
                .toolbarStyle()
            default:
                // No controls.
                EmptyView()
            }
        }
        .animation(.default, value: model.state)
        .animation(.default, value: model.featureAddingModel.geometryConstructionState)
        .animation(.default, value: model.geometryEditorModel.isStarted)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("Feature Editor Toolbar")
    }
    
    /// The toolbar's content that adapts its layout based on available space.
    private var adaptiveToolbar: some View {
        // Needed for 'controls' and 'addingControls' to sync their glass tint.
        GlassEffectContainer(spacing: 0) {
            ViewThatFits {
                VStack {
                    if model.state == .adding {
                        VStack(spacing: stackSpacing) {
                            addingControls
                        }
                        .toolbarStyle(.vertical)
                    }
                    
                    VStack(spacing: stackSpacing) {
                        controls
                    }
                    .toolbarStyle(.vertical)
                }
                .preference(key: OrientationPreferenceKey.self, value: .vertical)
                
                HStack {
                    HStack(spacing: stackSpacing) {
                        controls
                    }
                    .toolbarStyle(.horizontal)
                    
                    if model.state == .adding {
                        HStack(spacing: stackSpacing) {
                            addingControls
                        }
                        .toolbarStyle(.horizontal)
                    }
                }
                .preference(key: OrientationPreferenceKey.self, value: .horizontal)
                
                Menu {
                    if model.state == .adding {
                        addingControls
                        Divider()
                    }
                    controls
                } label: {
                    Label(
                        LocalizedStringResource(
                            "Editing Controls",
                            bundle: .toolkit,
                            comment: "A label for a menu containing controls for the feature editor."
                        ),
                        systemImage: "ellipsis"
                    )
                    .featureEditorToolbarControlPadding()
                    .toolbarStyle()
                }
#if targetEnvironment(macCatalyst)
                // Needed for Mac Catalyst to respect label sizing and hitbox padding.
                .buttonStyle(.plain)
                .foregroundStyle(.tint)
#endif
            }
        }
    }
    
    /// The control views for the toolbar.
    @ViewBuilder private var controls: some View {
        let geometryEditorModel = model.geometryEditorModel
        let geometryEditor = model.geometryEditorModel.geometryEditor
        ToolPicker(model: geometryEditorModel)
        DeleteButton(geometryEditor: geometryEditor)
        UndoButton(model: geometryEditorModel)
        RedoButton(geometryEditor: geometryEditor)
        SnapSettingsButton(model: geometryEditorModel)
    }
    
    /// The controls for completing or cancelling feature addition.
    @ViewBuilder private var addingControls: some View {
        Button(action: model.featureAddingModel.saveConstructedGeometry) {
            Label(
                LocalizedStringResource(
                    "Save",
                    bundle: .toolkit,
                    comment: "A button to save the new features created from the selected template."
                ),
                systemImage: "checkmark"
            )
            .featureEditorToolbarControlPadding()
        }
        .disabled(model.geometryEditorModel.geometry?.sketchIsValid == false)
        
        if #available(anyAppleOS 26, *) {
            Button(role: .cancel, action: cancelConstruction) {
                Label(LocalizedStringResource.cancel, systemImage: "xmark")
                    .featureEditorToolbarControlPadding()
            }
        } else {
            Button(action: cancelConstruction) {
                Label(LocalizedStringResource.cancel, systemImage: "trash")
                    .featureEditorToolbarControlPadding()
            }
        }
    }
}

@available(visionOS, unavailable)
extension FeatureEditorToolbar {
    /// The orientation of the feature editor toolbar.
    struct OrientationPreferenceKey: PreferenceKey {
        static func reduce(value: inout Axis?, nextValue: () -> Axis?) {
            value = nextValue()
        }
    }
    
    /// Cancels geometry construction.
    ///
    /// If a geometry has already been constructed, an alert is presented.
    private func cancelConstruction() {
        if model.geometryEditorModel.hasGeometryEdits {
            discardEditsAlertIsPresented = true
        } else {
            model.featureAddingModel.cancelConstruction()
        }
    }
}

/// A wrapper that allows `SwiftUI.GlassEffectContainer` to be used with iOS 18.
/// - Note: This can be removed once iOS 26 is the minimum supported version.
@available(visionOS, unavailable)
private struct GlassEffectContainer<Content: View>: View {
    /// The spacing for the container.
    let spacing: CGFloat?
    /// The content to display in the container.
    @ContentBuilder var content: () -> Content
    
    var body: some View {
        if #available(iOS 26, *) {
            SwiftUI.GlassEffectContainer(spacing: spacing, content: content)
        } else {
            content()
        }
    }
}

// MARK: - Controls

/// A button for deleting the geometry editor's currently selected element.
private struct DeleteButton: View {
    /// The geometry editor to be used by this button.
    let geometryEditor: GeometryEditor
    
    /// A Boolean value indicating whether the selected element can be deleted.
    @State private var canDeleteSelectedElement = false
    
    var body: some View {
        Button(action: geometryEditor.deleteSelectedElement) {
            Label(
                LocalizedStringResource(
                    "Delete Selected Element",
                    bundle: .toolkit,
                    comment: "A label for a button to delete the selected geometry editor element."
                ),
                systemImage: "circle.badge.minus"
            )
            .featureEditorToolbarControlPadding()
        }
        .disabled(!canDeleteSelectedElement)
        .task(id: ObjectIdentifier(geometryEditor)) {
            for await selectedElement in geometryEditor.$selectedElement {
                canDeleteSelectedElement = selectedElement?.canBeDeleted ?? false
            }
        }
    }
}

/// A button for redoing the geometry editor's last undone action.
private struct RedoButton: View {
    /// The geometry editor to be used by this button.
    let geometryEditor: GeometryEditor
    
    /// A Boolean value indicating whether the geometry editor can redo an action.
    @State private var canRedo = false
    
    var body: some View {
        Button(action: geometryEditor.redo) {
            Label(
                LocalizedStringResource(
                    "Redo",
                    bundle: .toolkit,
                    comment: "A label for a button to redo the last undone geometry editor action."
                ),
                systemImage: "arrow.uturn.forward"
            )
            .featureEditorToolbarControlPadding()
        }
        .disabled(!canRedo)
        .task(id: ObjectIdentifier(geometryEditor)) {
            for await canRedo in geometryEditor.$canRedo {
                self.canRedo = canRedo
            }
        }
    }
}

/// A button for undoing the geometry editor's last action.
private struct UndoButton: View {
    /// The geometry editor model used by this button.
    let model: GeometryEditorModel
    
    var body: some View {
        Button(action: model.geometryEditor.undo) {
            Label(
                LocalizedStringResource(
                    "Undo",
                    bundle: .toolkit,
                    comment: "A label for a button to undo the last geometry editor action."
                ),
                systemImage: "arrow.uturn.backward"
            )
            .featureEditorToolbarControlPadding()
        }
        .disabled(!model.canUndo)
    }
}

/// A button for presenting a settings view for configuring snapping.
private struct SnapSettingsButton: View {
    /// The geometry editor model used by this button.
    let model: GeometryEditorModel
    
    var body: some View {
        Button {
            model.syncSnapSourceSettings()
            model.snapSettingsAreBeingModified = true
        } label: {
            Label(
                LocalizedStringResource(
                    "Snap Settings",
                    bundle: .toolkit,
                    comment: "A label for a button to show settings for configuring snapping."
                ),
                systemImage: "gear"
            )
            .featureEditorToolbarControlPadding()
        }
    }
}

// MARK: - Helper

private extension CGFloat {
    /// The minimum toolbar size in any dimension.
    static var minToolbarDiameter: Double {
#if targetEnvironment(macCatalyst)
        23
#else
        29
#endif
    }
}

extension View {
    /// Applies the padding used by the feature editor toolbar controls to
    /// increase label hitboxes.
    func featureEditorToolbarControlPadding() -> some View {
        self.padding(5)
            .contentShape(.rect)
    }
}

@available(visionOS, unavailable)
private extension View {
    /// Applies the shared styling used by the feature editor toolbar and its
    /// controls.
    /// - Parameter orientation: The orientation of the toolbar's controls or
    /// `nil` for a standalone control.
    @ViewBuilder
    func toolbarStyle(_ orientation: Axis? = nil) -> some View {
        self.fixedSize()
            .frame(
                width: orientation == .horizontal ? nil : .minToolbarDiameter,
                height: orientation == .vertical ? nil : .minToolbarDiameter
            )
            .frame(
                minWidth: orientation == .horizontal ? .minToolbarDiameter : nil,
                minHeight: orientation == .vertical ? .minToolbarDiameter : nil
            )
            .labelStyle(.iconOnly)
            .font(.title2)
            .buttonStyle(.borderless)
            .padding(10)
            .toolbarBackground()
    }
    
    /// Applies the background styling used by the feature editor toolbar.
    /// - Note: This can be inlined once iOS 26 is the minimum supported version.
    @ViewBuilder
    private func toolbarBackground() -> some View {
        if #available(iOS 26, *) {
            self.glassEffect(.regular.interactive(true))
                .background {
                    // Prevents interaction from passing through the toolbar's glass background.
                    Color.clear
                        .contentShape(.capsule)
                        .accessibilityHidden(true)
                }
        } else {
            self.background(.regularMaterial)
                .clipShape(.capsule)
                .shadow(radius: 1)
                .allowsHitTesting(true)
        }
    }
}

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

import ArcGIS
import SwiftUI
import UniformTypeIdentifiers

/// The `FeatureFormView` component enables users to edit field values of a feature using
/// pre-configured forms, either from the Web Map Viewer or the Fields Maps Designer.
///
/// ![An image of the FeatureFormView component](FeatureFormView)
///
/// Forms are currently only supported in maps. The form definition is stored
/// in the web map itself and contains a title, description, and a list of "form elements".
///
/// `FeatureFormView` supports the display of form elements created by
/// the Map Viewer or Field Maps Designer, including:
///
/// - Attachments Element - used to display and edit attachments.
/// - Field Element - used to edit a single field of a feature with a specific "input type".
/// - Group Element - used to group elements together. Group Elements
/// can be expanded, to show all enclosed elements, or collapsed, hiding
/// the elements it contains.
/// - Text Element - used to display read-only plain or Markdown-formatted text.
/// - Utility Associations Element - used to edit associations in utility networks.
///
/// A Field Element has a single input type object. The following are the supported input types:
///
/// - Barcode - machine readable data
/// - Combo Box - long list of values in a coded value domain
/// - Date/Time - date/time picker
/// - Radio Buttons - short list of values in a coded value domain
/// - Switch - two mutually exclusive values
/// - Text Area - multi-line text area
/// - Text Box - single-line text box
///
/// **Features**
///
/// - Display a form editing view for a feature based on the feature form definition defined in a web map and obtained from either an `ArcGISFeature`, `ArcGISFeatureTable`, `FeatureLayer` or `SubtypeSublayer`.
/// - Uses native SwiftUI controls for editing, such as `TextEditor`, `TextField`, and `DatePicker` for consistent platform styling.
/// - Supports elements containing Arcade expression and automatically evaluates expressions for element visibility, editability, values, and "required" state.
/// - Add, delete, or rename feature attachments.
/// - Fully supports dark mode, as do all Toolkit components.
///
/// **Behavior**
///
/// As of 200.8, FeatureFormView uses a NavigationStack internally to support browsing utility network
/// associations. As a result, a FeatureFormView requires a navigation context isolated from any app-level
/// navigation. Basic apps without navigation can continue to place a FeatureFormView where desired.
/// More complex apps using NavigationStack or NavigationSplitView will need to relocate the FeatureFormView
/// outside of that navigation context. If the FeatureFormView can be presented modally (no background
/// interaction with the map is needed), consider using a Sheet. If a non-modal presentation is needed,
/// consider placing the FeatureFormView in a Floating Panel or Inspector, on the app-level navigation container.
/// On supported platforms, WindowGroups are another alternative to consider as a FeatureFormView container.
///
/// To see it in action, try out the [Examples](https://github.com/Esri/arcgis-maps-sdk-swift-toolkit/tree/main/Examples/Examples)
/// and refer to [FeatureFormExampleView.swift](https://github.com/Esri/arcgis-maps-sdk-swift-toolkit/blob/main/Examples/Examples/FeatureFormExampleView.swift)
/// in the project. To learn more about using the `FeatureFormView` see the <doc:FeatureFormViewTutorial>.
///
/// - Note: In order to capture video and photos as form attachments, your application will need
/// `NSCameraUsageDescription` and, `NSMicrophoneUsageDescription` entries in the
/// `Info.plist` file.
///
/// - Since: 200.4
public struct FeatureFormView: View {
    /// The geometry statuses of the forms in the component.
    private let geometryStatuses: [UUID: GeometryStatus]
    /// A Boolean value indicating whether the component is presented.
    private let isPresented: Binding<Bool>?
    /// A set containing the features to be edited.
    private let featureCreationSet: SharedTemplateFeatureCreationSet?
    
    /// The feature form view customization options to allow clients.
    private var customization: Customization?
    /// The forms to be edited.
    @Binding private var forms: [FeatureForm]
    /// The component's main model.
    @State private var model: Model
    /// The user-provided closure to perform when an ``Event`` occurs.
    private var onEventAction: EquatableAction<Event>?
    /// The user-provided closure to perform when a new feature form is shown in the navigation stack.
    private var onFeatureFormChangedAction: EquatableAction<FeatureForm>?
    /// The user-provided closure to perform when a ``EditingEvent`` occurs.
    @diagnose(DeprecatedDeclaration, as: ignored)
    var onFormEditingEventAction: EquatableAction<FeatureFormView.EditingEvent>?
    /// The form selected in the view.
    ///
    /// When `nil`, no form is selected and the group menu is visible.
    private var selection: Binding<FeatureForm?>?
    /// The visibility of validation errors in the form(s).
    private var validationErrorVisibility = ValidationErrorVisibility.automatic
    
    /// Initializes a Feature Form View.
    /// - Parameters:
    ///   - forms: The forms to be edited.
    ///   - isPresented: A Boolean value indicating if the view is presented.
    ///   - selection: The form selected in the view.
    ///   - geometryStatuses: The geometry statuses of the underlying features of forms in the
    ///   view, keyed by feature global IDs.
    /// - Precondition: `FeatureForm` instances are not duplicated.
    /// - Precondition: There is no more than one `FeatureForm` instance per unique
    /// `ArcGISFeature`.
    /// - Since: 300.3
    public init(
        forms: Binding<[FeatureForm]>,
        isPresented: Binding<Bool>? = nil,
        selection: Binding<FeatureForm?>? = nil,
        geometryStatuses: [UUID: GeometryStatus] = [:]
    ) {
        precondition(
            forms.wrappedValue.count == Set(forms.wrappedValue.map(ObjectIdentifier.init)).count,
            "'FeatureForm' instances must not be duplicated."
        )
        precondition(
            forms.wrappedValue.count == Set(forms.wrappedValue.map(\.feature.globalID)).count,
            "There should be no more than one 'FeatureForm' instance per unique 'ArcGISFeature'."
        )
        _forms = forms
        _model = .init(initialValue: .init(forms: forms.wrappedValue)!)
        self.geometryStatuses = geometryStatuses
        self.isPresented = isPresented
        self.selection = selection ?? .constant(nil)
        self.featureCreationSet = nil
    }
    
    /// Initializes a Feature Form View.
    /// - Parameters:
    ///   - featureCreationSet: A set containing the features to be edited.
    ///   - isPresented: A Boolean value indicating if the view is presented.
    ///   - selection: The form selected in the view.
    ///   - geometryStatuses: The geometry statuses of the underlying features of forms in the
    ///   view, keyed by feature global IDs.
    /// - Since: 300.3
    public init(
        featureCreationSet: SharedTemplateFeatureCreationSet,
        isPresented: Binding<Bool>? = nil,
        selection: Binding<FeatureForm?>? = nil,
        geometryStatuses: [UUID: GeometryStatus] = [:]
    ) {
        _forms = .constant([])
        _model = .init(initialValue: .init(featureCreationSet: featureCreationSet))
        self.geometryStatuses = geometryStatuses
        self.isPresented = isPresented
        self.selection = selection ?? .constant(nil)
        self.featureCreationSet = featureCreationSet
    }
    
    public var body: some View {
        groupMenuOrFormStack
            .environment(\.customization, customization)
            .environment(model)
            .onAppear {
                model.isPresented = isPresented?.wrappedValue
            }
            .onChange(of: forms.compactMap(\.feature.globalID)) { oldIDs, newIDs in
                sync(oldIDs, with: newIDs) { addedID in
                    if let addedForm = forms.first(where: { $0.feature.globalID == addedID }) {
                        model.add(addedForm)
                    }
                } deletion: { deletedID in
                    if let removedForm = model.forms.first(where: { $0.feature.globalID == deletedID }) {
                        model.remove(removedForm)
                    }
                }
            }
            .onChange(of: geometryStatuses, initial: true) {
                let allIDs = Set(model.forms.compactMap(\.feature.globalID))
                let reportedIDs = Set(geometryStatuses.keys)
                let removals = allIDs.subtracting(reportedIDs)
                removals.forEach { model.setGeometryStatus(nil, forFeatureWithGlobalID: $0) }
                for (globalID, status) in geometryStatuses {
                    model.setGeometryStatus(status, forFeatureWithGlobalID: globalID)
                }
            }
            .onChange(of: model.forms.compactMap(\.feature.globalID)) { oldIDs, newIDs in
                guard featureCreationSet == nil else {
                    // When the view is initialized with a feature creation set,
                    // `model.forms` will still be populated but there is no
                    // need to sync changes in this property back to the binding.
                    return
                }
                sync(oldIDs, with: newIDs) { addedID in
                    if let addedForm = model.forms.first(where: { $0.feature.globalID == addedID }),
                       !forms.contains(where: { $0.feature.globalID == addedID }) {
                        forms.append(addedForm)
                    }
                } deletion: { deletedID in
                    forms.removeAll(where: { $0.feature.globalID == deletedID })
                }
            }
            .onChange(of: model.isPresented) { _, newValue in
                if let newValue, let isPresented, newValue != isPresented.wrappedValue {
                    isPresented.wrappedValue = newValue
                }
            }
            .onChange(of: model.selectedForm?.feature.globalID, initial: true) {
                selection?.wrappedValue = model.selectedForm
            }
            .onChange(of: onEventAction) {
                model.onEventAction = onEventAction?.action
            }
            .onChange(of: onFeatureFormChangedAction) {
                model.onFeatureFormChangedAction = onFeatureFormChangedAction?.action
            }
            .onChange(of: onFormEditingEventAction) {
                model.onFormEditingEventAction = onFormEditingEventAction?.action
            }
            .onChange(
                of: (selection?.wrappedValue as? FeatureForm)?.feature.globalID
            ) { oldValue, newValue in
                if let form = selection?.wrappedValue,
                   form.feature.globalID != model.selectedForm?.feature.globalID {
                    model.select(form)
                } else if oldValue != nil && newValue == nil {
                    model.clearSelection()
                }
            }
            .onChange(of: featureCreationSet?.id) {
                model = if let featureCreationSet {
                    .init(featureCreationSet: featureCreationSet)
                } else {
                    .init()!
                }
            }
            .onChange(of: validationErrorVisibility) {
                model.validationErrorVisibility = validationErrorVisibility
            }
    }
    
    /// Either the navigation stack for the ``FeatureFormView/Model/selectedForm`` or the
    /// group menu if no form is selected.
    var groupMenuOrFormStack: some View {
        Group {
            if let formModel = model.selectedModel {
                FormStack(formModel: formModel)
            } else {
                GroupMenu()
                    .transition(.move(edge: .bottom))
            }
        }
        .saveErrorAlert(model)
        .unsavedEditsAlert(model)
        .validationErrorsAlert(model)
    }
}

public extension FeatureFormView {
    /// Sets a closure to perform when an event occurs.
    /// - Parameter action: The closure to perform when the event occurs.
    /// - Since: 300.3
    func onEvent(perform action: @escaping (Event) -> Void) -> Self {
        var copy = self
        copy.onEventAction = .init(action)
        return copy
    }
    
    /// Sets the visibility of validation errors on the form.
    /// - Parameter visibility: The preferred visibility of validation errors in the form.
    ///
    /// `FeatureFormView` will automatically show validation errors on fields once they've received
    /// user interaction or the user has attempted to save the form with the built-in "Save" buttons.
    ///
    /// If it's preferred that validation errors are always shown, override the default behavior with this
    /// modifier, passing `.visible`.
    func validationErrors(_ visibility: ValidationErrorVisibility) -> Self {
        var copy = self
        copy.validationErrorVisibility = visibility
        return copy
    }
}

public extension FeatureFormView /* Deprecated */ {
    /// Initializes a form view.
    /// - Parameters:
    ///   - root: The feature form defining the editing experience.
    ///   - isPresented: A Boolean value indicating if the view is presented.
    /// - Since: 200.8
    /// - Note: Deprecated at 300.3. Use ``FeatureFormView/init(forms:isPresented:selection:geometryStatuses:)`` instead.
    @available(*, deprecated, renamed: "FeatureFormView.init(forms:isPresented:selection:geometryStatuses:)")
    init(root: FeatureForm, isPresented: Binding<Bool>? = nil) {
        _forms = .constant([root])
        _model = .init(initialValue: .init(forms: [root])!)
        self.geometryStatuses = [:]
        self.isPresented = isPresented
        self.featureCreationSet = nil
    }
    
    /// Sets the visibility of the save and discard buttons on the form.
    /// - Parameter visibility: The visibility of the save and discard buttons.
    /// - Since: 200.8
    /// - Note: Deprecated at 300.3. The component no longer has a Discard button.
    @available(*, deprecated, message: "Hiding the save button is no longer supported.")
    func editingButtons(_ visibility: Visibility) -> Self {
        return self
    }
    
    /// Sets whether navigation to forms for features associated via utility association form
    /// elements is disabled.
    ///
    /// Use this modifier to conditionally disable navigation into other forms.
    /// - Parameter disabled: A Boolean value that determines whether navigation is disabled.
    /// Pass `true` to disable navigation; otherwise, pass `false`.
    /// - Since: 200.8
    /// - Note: Deprecated at 300.3.
    @available(*, deprecated, message: "Disabling navigation is no longer supported.")
    func navigationDisabled(_ disabled: Bool) -> Self {
        return self
    }
    
    /// Sets a closure to perform when a new feature form is shown in the view.
    ///
    /// This can happen when navigating through the associations in a `UtilityAssociationsFormElement`.
    /// - Parameter action: The closure to perform when the new feature form is shown.
    /// - Since: 200.8
    /// - Note: Deprecated at 300.3. Use the `selection` parameter on
    /// ``FeatureFormView/init(forms:isPresented:selection:geometryStatuses:)``
    /// or ``FeatureFormView/init(set:isPresented:selection:geometryStatuses:)``
    /// instead.
    @available(*, deprecated)
    func onFeatureFormChanged(perform action: @escaping (FeatureForm) -> Void) -> Self {
        var copy = self
        copy.onFeatureFormChangedAction = .init(action)
        return copy
    }
    
    /// Sets a closure to perform when a form editing event occurs.
    /// - Parameter action: The closure to perform when the form editing event occurs.
    /// - Since: 200.8
    /// - Note: Deprecated at 300.3. Use ``FeatureFormView/onEvent(perform:)`` to
    /// monitor events.
    @available(*, deprecated, message: "Use 'FeatureFormView.onEvent(perform:)' instead.")
    func onFormEditingEvent(perform action: @escaping (EditingEvent) -> Void) -> Self {
        var copy = self
        copy.onFormEditingEventAction = .init(action)
        return copy
    }
}

private extension View /* Alerts */ {
    /// An alert for save errors.
    func saveErrorAlert(_ model: FeatureFormView.Model) -> some View {
        @Bindable var model = model
        return alert(
            LocalizedStringResource(
                "The form wasn't submitted",
                bundle: .toolkit,
                comment: "The title shown when the feature form failed to save."
            ),
            item: $model.finishEditsError,
            actions: { _ in },
            message: { error in
                Text(
                    """
                    Finish editing failed.
                    \(error.localizedDescription)
                    """,
                    bundle: .toolkitModule,
                    comment: """
                        The message shown when a form could not be \
                        submitted with additional details.
                        """
                )
            }
        )
    }
    
    /// An alert for abandoning unsaved edits.
    func unsavedEditsAlert(_ model: FeatureFormView.Model) -> some View {
        @Bindable var model = model
        return alert(
            Text(
                "Discard Edits?",
                bundle: .toolkitModule,
                comment: """
                    A question asking if the user would like to discard their \
                    unsaved edits.
                    """
            ),
            isPresented: $model.alertForUnsavedEditsIsPresented,
            actions: {
                Button(role: .destructive) {
                    model.discard(ignoreEdits: true)
                } label: {
                    Text.discardEdits
                }
                Button(role: .cancel) {
                    model.alertForUnsavedEditsIsPresented = false
                } label: {
                    Text.continueEditing
                }
            },
            message: {
                Text(
                    "Edits will be lost.",
                    bundle: .toolkitModule,
                    comment: """
                        A message explaining that unsaved edits will be lost \
                        if the user continues to dismiss the component without \
                        saving.
                        """
                )
            }
        )
    }
    
    /// An alert for validation errors.
    func validationErrorsAlert(_ model: FeatureFormView.Model) -> some View {
        @Bindable var model = model
        return alert(
            Text(
                "Validation Errors",
                bundle: .toolkitModule,
                comment: """
                    A label indicating the feature form has validation errors.
                    """
            ),
            isPresented: $model.alertForValidationErrorsIsPresented,
            actions: {
                Button(role: .cancel) {
                    model.alertForUnsavedEditsIsPresented = false
                } label: {
                    Text.continueEditing
                }
            },
            message: {
                Text(
                    """
                    You have ^[\(model.totalErrorCount) errors](inflect: true) \
                    that must be fixed before saving.
                    """,
                    bundle: .toolkitModule,
                    comment: """
                        A message explaining that the indicated number \
                        of validation errors must be resolved before \
                        saving the feature form.
                        """
                )
            }
        )
    }
}

private extension Text {
    static var continueEditing: Self {
        .init(
            "Continue Editing",
            bundle: .toolkitModule,
            comment: "A label for a button to continue editing the feature form."
        )
    }
}

public extension FeatureFormView {
    /// The source for an attachment.
    enum AttachmentSource {
        /// Specifies the attachment data is stored in a Data struct.
        case data(Data)
        /// Specifies the attachment data is stored in a file represented by a URL.
        case url(URL)
    }
    
    /// A protocol for defining customization actions for a Feature Form view.
    protocol Customization : Sendable {
        /// The custom method called when the user is in the process of adding a new attachment. This allows clients access to
        /// the attachment data prior to adding the attachment and can be used for modifying the data, such as adding a copyright
        /// notice, watermark, or blurring personally identifying information. Because attachments can be loaded
        /// from a file, from the user's Photo Library, or taken as an image or video from the camera, the actual data representing
        /// that attachment can be either in the form of `Data` or an on-disk file represented by a `URL`.
        /// Adding the attachment to `AttachmentFormElement` is still handled by the `FeatureFormView` Toolkit component.
        ///
        /// - Parameters:
        ///   - utType: The UTType of the attachment. This allows clients to only perform actions on
        ///   specific types of attachments, such as images, videos, audio files, etc.
        ///   - source: The source of the attachment, either Data or a URL.
        /// - Returns: The `AttachmentSource` representing the newly modified attachment data. This should be the
        /// same UTType as the argument to `addAttachmentAction` and should match the format of the
        /// `AttachmentSource` passed in. If the return value is `nil`, the original unmodified attachment will be used.
        /// If this method throws, an error will be displayed in the feature form stating the attachment can't be added.
        func addAttachment(
            utType: UTType,
            source: AttachmentSource
        ) async throws -> AttachmentSource?
    }
    
    /// Sets the customization object for the view.
    /// - Parameter customization: The customization object.
    func customization(_ customization: Customization) -> Self {
        var copy = self
        copy.customization = customization
        return copy
    }
}

extension FeatureFormView.Customization {
    public func addAttachment(
        utType: UTType,
        source: FeatureFormView.AttachmentSource
    ) async throws -> FeatureFormView.AttachmentSource? {
        return source
    }
}

private extension FeatureFormView {
    /// Computes the difference between two collections of UUIDs and calls a closure for each
    /// addition and deletion.
    /// - Parameters:
    ///   - a: The first collection.
    ///   - b: The second collection.
    ///   - addition: The closure to run for every addition.
    ///   - deletion: The closure to run for every deletion.
    func sync(_ a: [UUID], with b: [UUID], addition: (UUID) -> Void, deletion: (UUID) -> Void) {
        let setA = Set(a)
        let setB = Set(b)
        let additions = setB.subtracting(setA)
        let deletions = setA.subtracting(setB)
        additions.forEach(addition)
        deletions.forEach(deletion)
    }
}

private extension SharedTemplateFeatureCreationSet {
    /// The object identifier of the set.
    var id: ObjectIdentifier { .init(self) }
}

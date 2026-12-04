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

internal import os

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
    /// The model for the feature form view.
    @State private var featureFormViewModel = FeatureFormViewModel()
    
    /// A binding to a Boolean value that determines whether the view is presented.
    private let isPresented: Binding<Bool>?
    /// The root feature form.
    private let rootFeatureForm: FeatureForm?
    
    /// The feature form view customization options to allow clients.
    var customization: Customization?
    /// The visibility of the "save" and "discard" buttons.
    var editingButtonsVisibility: Visibility = .automatic
    /// A Boolean which declares whether navigation to forms for features associated via utility association
    /// form elements is disabled.
    var navigationIsDisabled = false
    /// The user-provided closure to perform when a new feature form is shown in the navigation stack.
    var onFeatureFormChanged: ((FeatureForm) -> Void)?
    /// The user-provided closure to perform when a ``EditingEvent`` occurs.
    var onFormEditingEventAction: FormEditingEventAction?
    /// The developer configurable validation error visibility.
    var validationErrorVisibilityExternal = ValidationErrorVisibility.automatic
    
    /// Initializes a form view.
    /// - Parameters:
    ///   - root: The feature form defining the editing experience.
    ///   - isPresented: A Boolean value indicating if the view is presented.
    /// - Since: 200.8
    public init(root: FeatureForm, isPresented: Binding<Bool>? = nil) {
        self.isPresented = isPresented
        self.rootFeatureForm = root
    }
    
    public var body: some View {
        if let rootFeatureForm {
            NavigationStack(path: $featureFormViewModel.navigationPath) {
                EmbeddedFeatureFormView(form: rootFeatureForm)
                    // Refresh the navigation stack's root view when the root
                    // feature form changes.
                    .id(ObjectIdentifier(rootFeatureForm))
                    .navigationDestination(for: NavigationPathItem.self) { itemType in
                        switch itemType {
                        case let .form(form):
                            EmbeddedFeatureFormView(form: form)
                        case let .utilityAssociationAssetTypesView(form, element, filter, source):
                            UtilityAssociationAssetTypesView(
                                element: element,
                                filter: filter,
                                form: form,
                                source: source
                            )
                            .featureFormToolbar(form)
                            .navigationBarTitleDisplayMode(.inline)
                            .navigationTitle(source.name)
                        case let .utilityAssociationCreationView(form, element, filter, candidate):
                            UtilityAssociationCreationView(
                                candidate: candidate,
                                element: element,
                                filter: filter,
                                form: form
                            )
                            .featureFormToolbar(form)
                            .navigationBarTitleDisplayMode(.inline)
                            .navigationTitle(newAssociation)
                        case let .utilityAssociationDetailsView(form, element, associationResult):
                            UtilityAssociationDetailsView(
                                associationResult: associationResult,
                                element: element,
                                form: form
                            )
                            .featureFormToolbar(form)
                            .navigationBarTitleDisplayMode(.inline)
                        case let .utilityAssociationFeatureCandidatesView(form, element, filter, source, assetType):
                            UtilityAssociationFeatureCandidatesView(
                                assetType: assetType,
                                element: element,
                                filter: filter,
                                form: form,
                                source: source
                            )
                            .featureFormToolbar(form)
                            .navigationBarTitleDisplayMode(.inline)
                            .navigationTitle(assetType.name)
                        case let .utilityAssociationFeatureSourcesView(form, element, filter):
                            UtilityAssociationFeatureSourcesView(
                                element: element,
                                filter: filter,
                                form: form
                            )
                            .featureFormToolbar(form)
                            .navigationBarTitleDisplayMode(.inline)
                            .navigationTitle(networkDataSource)
                        case let .utilityAssociationFilterResultView(form, element, filter):
                            UtilityAssociationsFilterResultView(
                                element: element,
                                filter: filter,
                                form: form
                            )
                            .featureFormToolbar(form)
                            .navigationBarTitleDisplayMode(.inline)
                            .navigationTitle(filter.title, subtitle: featureFormViewModel.getModel(form)?.title ?? "")
                        case let .utilityAssociationGroupResultView(form, element, filter, formSource):
                            UtilityAssociationGroupResultView(
                                element: element,
                                featureFormSource: formSource,
                                filter: filter,
                                form: form
                            )
                            .featureFormToolbar(form)
                            .navigationBarTitleDisplayMode(.inline)
                        }
                    }
            }
            // Alert for abandoning unsaved edits
            .alert(
                !featureFormViewModel.presentedFormHasValidationErrors ? discardEditsQuestion : validationErrors,
                isPresented: alertForUnsavedEditsIsPresented,
                actions: {
                    if let (willNavigate, continuation) = featureFormViewModel.navigationAlertInfo {
                        Button(role: .destructive) {
                            featureFormViewModel.presentedForm?.discardEdits()
                            onFormEditingEventAction?(.discardedEdits(willNavigate: willNavigate))
                            featureFormViewModel.validationErrorVisibilityInternal = .automatic
                            continuation()
                        } label: {
                            Text.discardEdits
                        }
                        .onAppear {
                            if featureFormViewModel.presentedFormHasValidationErrors {
                                featureFormViewModel.validationErrorVisibilityInternal = .visible
                            }
                        }
                        if !featureFormViewModel.presentedFormHasValidationErrors {
                            Button {
                                Task {
                                    do {
                                        try await featureFormViewModel.presentedForm?.finishEditing()
                                        onFormEditingEventAction?(.savedEdits(willNavigate: willNavigate))
                                        continuation()
                                    } catch {
                                        featureFormViewModel.finishEditingError = error
                                    }
                                }
                            } label: {
                                saveEdits
                            }
                        }
                        Button(role: .cancel) {
                            alertForUnsavedEditsIsPresented.wrappedValue = false
                        } label: {
                            continueEditing
                        }
                    }
                },
                message: {
                    if featureFormViewModel.presentedFormHasValidationErrors {
                        Text(
                            "You have ^[\(featureFormViewModel.presentedForm?.elementValidationErrors.count ?? 0) error](inflect: true) that must be fixed before saving.",
                            bundle: .toolkitModule,
                            comment:
                                """
                                A message explaining that the indicated number
                                of validation errors must be resolved before
                                saving the feature form.
                                """
                        )
                    } else {
                        Text(
                            "Updates to the form will be lost.",
                            bundle: .toolkitModule,
                            comment:
                                """
                                A message explaining that unsaved edits will be
                                lost if the user continues to dismiss the form
                                without saving.
                                """
                        )
                    }
                }
            )
            // Alert for finish editing errors
            .alert(
                Text(
                    "The form wasn't submitted",
                    bundle: .toolkitModule,
                    comment: "The title shown when the feature form failed to save."
                ),
                isPresented: alertForFinishEditingErrorsIsPresented,
                actions: {},
                message: {
                    if let error = featureFormViewModel.finishEditingError {
                        Text(
                            """
                            Finish editing failed.
                            \(String(describing: error))
                            """,
                            bundle: .toolkitModule,
                            comment:
                                """
                                The message shown when a form could not be 
                                submitted with additional details.
                                """
                        )
                    } else {
                        Text(
                            "Finish editing failed.",
                            bundle: .toolkitModule,
                            comment: "The message shown when a form could not be submitted."
                        )
                    }
                }
            )
            .animation(.default, value: ObjectIdentifier(rootFeatureForm))
            .environment(featureFormViewModel)
            .environment(\.customization, customization)
            .environment(\.editingButtonVisibility, editingButtonsVisibility)
            .environment(\.isPresented, isPresented)
            .environment(\.navigationIsDisabled, navigationIsDisabled)
            .environment(\.onFormEditingEventAction, onFormEditingEventAction)
            .environment(\.validationErrorVisibilityExternal, validationErrorVisibilityExternal)
            .onChange(of: featureFormViewModel.navigationPath) {
                if let presentedItem = featureFormViewModel.navigationPath.last {
                    onFormEditingEventAction?(.navigationChanged(presentedItem))
                }
            }
            .onChange(of: ObjectIdentifier(rootFeatureForm), initial: true) {
                featureFormViewModel.setRootForm(rootFeatureForm)
            }
            .onPreferenceChange(PresentedFeatureFormPreferenceKey.self) {
                guard let embeddedFeatureFormViewModel = $0?.object else { return }
                formChangedAction(embeddedFeatureFormViewModel.featureForm)
            }
        }
    }
}

public extension FeatureFormView {
    /// Represents events that occur during the form editing lifecycle.
    /// These events notify you when the user has performed an action within the form.
    /// - Since: 200.8
    enum EditingEvent {
        /// Indicates that the user has discarded their edits.
        /// - Parameter willNavigate: A Boolean value indicating whether the view will navigate after discarding.
        case discardedEdits(willNavigate: Bool)
        /// The view presented in the view changed.
        /// - Since: 300.0
        case navigationChanged(NavigationPathItem)
        /// Indicates that the user has saved their edits.
        /// - Parameter willNavigate: A Boolean value indicating whether the view will navigate after saving.
        case savedEdits(willNavigate: Bool)
        /// Indicates that the user has tapped on an option to visualize a feature on the map.
        /// - Since: 300.0
        case showOnMapRequested(ArcGISFeature)
    }
    
    /// Sets the visibility of the save and discard buttons on the form.
    /// - Parameter visibility: The visibility of the save and discard buttons.
    /// - Since: 200.8
    func editingButtons(_ visibility: Visibility) -> Self {
        var copy = self
        copy.editingButtonsVisibility = visibility
        return copy
    }
    
    /// Sets whether navigation to forms for features associated via utility association form
    /// elements is disabled.
    ///
    /// Use this modifier to conditionally disable navigation into other forms.
    /// - Parameter disabled: A Boolean value that determines whether navigation is disabled. Pass `true` to disable navigation; otherwise, pass `false`.
    /// - Since: 200.8
    func navigationDisabled(_ disabled: Bool) -> Self {
        var copy = self
        copy.navigationIsDisabled = disabled
        return copy
    }
    
    /// Sets a closure to perform when a new feature form is shown in the view.
    ///
    /// This can happen when navigating through the associations in a `UtilityAssociationsFormElement`.
    /// - Parameter action: The closure to perform when the new feature form is shown.
    /// - Since: 200.8
    func onFeatureFormChanged(perform action: @escaping (FeatureForm) -> Void) -> Self {
        var copy = self
        copy.onFeatureFormChanged = action
        return copy
    }
    
    /// Sets a closure to perform when a form editing event occurs.
    /// - Parameter action: The closure to perform when the form editing event occurs.
    /// - Since: 200.8
    func onFormEditingEvent(perform action: @escaping (EditingEvent) -> Void) -> Self {
        var copy = self
        copy.onFormEditingEventAction = .init(action: action)
        return copy
    }
}

extension FeatureFormView {
    /// A Boolean value indicating whether the finish editing error alert is presented.
    var alertForFinishEditingErrorsIsPresented: Binding<Bool> {
        Binding {
            featureFormViewModel.finishEditingError != nil
        } set: { newIsPresented in
            if !newIsPresented {
                featureFormViewModel.finishEditingError = nil
            }
        }
    }
    
    /// A Boolean value indicating whether the unsaved edits alert is presented.
    var alertForUnsavedEditsIsPresented: Binding<Bool> {
        Binding {
            featureFormViewModel.navigationAlertInfo != nil
        } set: { newIsPresented in
            if !newIsPresented {
                featureFormViewModel.navigationAlertInfo = nil
            }
        }
    }
    
    /// The closure to perform when the presented feature form changes.
    ///
    /// - Note: This action has the potential to be called under four scenarios. Whenever an
    /// ``EmbeddedFeatureFormView`` appears (which can happen during forward
    /// or reverse navigation) and whenever a ``UtilityAssociationGroupResultView`` appears
    /// (which can also happen during forward or reverse navigation). Because those two views (and the
    /// intermediate ``UtilityAssociationsFilterResultView`` are all considered to be apart of
    /// the same ``FeatureForm`` make sure not to over-emit form handling events.
    var formChangedAction: (FeatureForm) -> Void {
        { featureForm in
            if featureForm.feature.globalID != featureFormViewModel.presentedForm?.feature.globalID {
                featureFormViewModel.setPresentedForm(featureForm)
                onFeatureFormChanged?(featureForm)
            }
        }
    }
    
    // MARK: Localized text
    
    var continueEditing: Text {
        .init(
            "Continue Editing",
            bundle: .toolkitModule,
            comment: "A label for a button to continue editing the feature form."
        )
    }
    
    var discardEditsQuestion: Text {
        .init(
            "Discard Edits?",
            bundle: .toolkitModule,
            comment: "A question asking if the user would like to discard their unsaved edits."
        )
    }
    
    var networkDataSource: Text {
        .init(
            "Network Data Source",
            bundle: .toolkitModule,
            comment: """
                A navigation title for a page listing
                data sources in a utility network.
                """
        )
    }
    
    var newAssociation: Text {
        .init(
            "New Association",
            bundle: .toolkitModule,
            comment: "A navigation title for a view to create a new association in."
        )
    }
    
    var saveEdits: Text {
        .init(
            "Save Edits",
            bundle: .toolkitModule,
            comment: "A label for a button to save edits."
        )
    }
    
    var validationErrors: Text {
        .init(
            "Validation Errors",
            bundle: .toolkitModule,
            comment: "A label indicating the feature form has validation errors."
        )
    }
}

extension Logger {
    /// A logger for the feature form view.
    static var featureFormView: Logger {
        Logger(subsystem: "com.esri.ArcGISToolkit", category: "FeatureFormView")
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

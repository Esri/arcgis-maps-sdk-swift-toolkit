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

internal import os

extension FeatureFormView {
    /// A model for the ``FeatureFormView`` component.
    /// - Since: 300.3
    @MainActor @Observable
    final class Model {
        // MARK: Public members
        
        /// Initializes a model for the view, creating a `FeatureFormGroup` with the provided
        /// forms.
        /// - Parameter forms: The initial set of forms to be edited in the view.
        /// - Returns: An initialized model, or `nil` if any of the forms have already been used
        /// to initialize another model.
        /*public*/ convenience init?(forms: [FeatureForm] = []) {
            guard let group = FeatureFormGroup(forms: forms) else { return nil }
            self.init(group: group)
        }
        
        /// Initializes a model for the view, creating a a `FeatureFormGroup` with a shared
        /// template feature set.
        ///
        /// The members of a `FeatureFormGroup` are not editable when it is created with a
        /// shared template feature creation set.
        /// - Parameter featureCreationSet: The set to create the underlying
        /// `FeatureFormGroup` with.
        /// - Returns: An initialized model.
        /*public*/ convenience init(
            featureCreationSet: SharedTemplateFeatureCreationSet
        ) {
            fatalError("Not implemented.")
//            guard let group = FeatureFormGroup(
//                featureCreationSet: featureCreationSet
//            ) else { return nil }
//            self.init(group: group)
        }
        
        /// Adds a `FeatureForm` to the underlying `FeatureFormGroup`.
        /// - Parameters:
        ///   - form: The new form to be added to the group.
        ///   - select: A Boolean value indicating whether the added form should
        /// become the ``selectedForm``.
        ///
        /// - Note: This can not be used when the model was created with a
        /// `SharedTemplateFeatureCreationSet`. When it was, the underlying group is
        /// considered final.
        /*public*/ func add(_ form: FeatureForm, select: Bool = false) {
            guard group.featureCreationSet == nil else { return }
            add(form, select: select, recordAsBrowsed: false)
        }
        
        /// Resets the model, clearing all added forms.
        ///
        /// - Note: This can not be used when the model was created with a
        /// `SharedTemplateFeatureCreationSet`. When it was, the underlying group is
        /// considered final.
        /*public*/ func reset() {
            guard group.featureCreationSet == nil else { return }
            clearSelection()
            backStack.removeAll()
            formModels.removeAll()
            validationErrorVisibilityInternal = .automatic
            for form in group.forms {
                do {
                    try group.removeForm(form)
                } catch {
                    Logger.featureFormView.error(
                        "Failed to remove form from group. \(error.localizedDescription)"
                    )
                }
            }
        }
        
        /// Sets the geometry status for the provided feature.
        ///
        /// When ``FeatureFormView/GeometryStatus/invalid`` or
        /// ``FeatureFormView/GeometryStatus/valid`` are provided, the component
        /// considers the feature edited. If `.none`, the component considers the feature
        /// not-edited.
        /// - Parameters:
        ///   - status: The status of the in-memory feature's geometry.
        ///   - id: The global ID of the feature to update the geometry status for.
        /// - Since: 300.3
        /*public*/ func setGeometryStatus(
            _ status: GeometryStatus?,
            for id: UUID
        ) {
            formModel(id: id)?.geometryStatus = status
        }
        
        /// A stream of ``FeatureFormView/Event``s.
        /*public*/ var events: AsyncStream<Event> {
            eventStream
        }
        
        /// The forms being edited in the underlying `FeatureFormGroup`.
        /*public*/ var forms: [FeatureForm] {
            formModels
                .values
                .filter { model in
                    !model.createdViaUtilityAssociation
                    || model.hasAttributeOrGeometryEdits
                }
                .map(\.featureForm)
        }
        
        /// The form selected in the component.
        ///
        /// `nil` when no form is selected and the group menu is showing.
        /*public*/ var selectedForm: FeatureForm? {
            selectedModel?.featureForm
        }
        
        /// The visibility of validation errors in the form(s).
        /*public*/ var validationErrorVisibility = ValidationErrorVisibility.automatic
        
        // MARK: Internal members
        
        isolated deinit {
            eventStreamContinuation.finish()
            taskForDiscarding?.cancel()
            taskForInitialEvaluation?.cancel()
            taskForSaving?.cancel()
        }
        
        /// Adds a `FeatureForm` to the group.
        /// - Parameters:
        ///   - form: The new form to be added to the group.
        ///   - select: A Boolean value indicating whether the added form should become the
        ///   ``selectedForm``.
        ///   - recordAsBrowsed: A Boolean value indicating whether the add is happening as
        ///   a result of browsing utility associations in a form.
        func add(_ form: FeatureForm, select: Bool, recordAsBrowsed: Bool) {
            defer {
                // Select the form, if directed, or if no form is already selected.
                if select || selectedModel == nil {
                    self.select(form)
                }
            }
            
            guard let id = form.feature.globalID else {
                Logger.featureFormView.warning(
                    "The feature cannot be added because the its global ID is not available."
                )
                return
            }
            
            guard !formModels.keys.contains(id) else {
                Logger.featureFormView.info("Feature \(id.description) is already added.")
                return
            }
            
            do {
                try group.addForm(form)
                _ = addFormModel(form, isAssociation: recordAsBrowsed)
            } catch {
                Logger.featureFormView.error("Error adding form. \(error.localizedDescription)")
            }
        }
        
        /// Unsets the active form.
        /// - Parameter clearBackStack: A Boolean value indicating whether the navigation
        /// history should also be cleared.
        func clearSelection(clearBackStack: Bool = true) {
            guard let selectedModel = selectedModel.take() else { return }
            if clearBackStack {
                backStack.removeAll()
            } else {
                backStack.append(selectedModel)
            }
        }
        
        /// Discards edits on all forms in the underlying group and closes the component if a
        /// presentation binding was provided.
        /// - Parameter ignoreEdits: A Boolean value indicating if the user should be
        /// warned of unsaved edits before discarding.
        func discard(ignoreEdits: Bool = false) {
            if groupHasEdits && !ignoreEdits {
                alertForUnsavedEditsIsPresented = true
            } else {
                taskForDiscarding?.cancel()
                taskForDiscarding = Task { [weak self] in
                    guard let self else { return }
                    try? await self.group.discardEdits()
                    self.reportEditingEvent(.discarded)
                    if self.isPresented != nil {
                        self.isPresented = false
                    }
                }
            }
        }
        
        /// Returns a form model for a form in the group with a feature with a matching global ID.
        ///
        /// If no such model exists in the set of form models but the form is in the group, a new
        /// model is created and added to the set before being returned.
        /// - Parameter globalID: The global ID of a feature.
        /// - Returns: The matching form model.
        func formModel(id globalID: UUID) -> FormModel? {
            return if let model = formModels[globalID] {
                model
            } else if let groupMember = group.forms.first(
                where: { $0.feature.globalID == globalID }
            ) {
                addFormModel(groupMember)
            } else {
                nil
            }
        }
        
        /// Returns the user to the previous ``selectedForm`` if
        /// they are at the root of the current form's navigation stack, otherwise removes the top
        /// item from the current form's navigation stack.
        func navigateBack() {
            guard let selectedModel else { return }
            if selectedModel.navigationPath.isEmpty, canGoBack {
                // Back into the previous visited form in the group.
                popBackStack()
            } else if !selectedModel.navigationPath.isEmpty {
                // Back into the previous view in the current form's navigation path.
                selectedModel.navigationPath.removeLast()
            }
        }
        
        /// Removes the provided form from the group.
        /// - Parameter form: The form to be removed.
        func remove(_ form: FeatureForm) {
            guard let id = form.feature.globalID else {
                Logger.featureFormView.warning(
                    "The feature cannot be added because the its global ID is not available."
                )
                return
            }
            
            if selectedForm?.feature.globalID == id {
                clearSelection()
            }
            
            do {
                try group.removeForm(form)
            } catch {
                Logger.featureFormView.error(
                    "Failed to remove form from group. \(error.localizedDescription)"
                )
            }
        }
        
        /// Multiplexes ``FeatureFormView/Event``s to
        /// ``events`` and
        /// ``FeatureFormView/onFormEditingEvent(perform:)``.
        func reportEditingEvent(_ event: Event) {
            /// Delivers editing events to the deprecated
            /// ``FeatureFormView/onFormEditingEvent(perform:)`` modifier.
            @diagnose(DeprecatedDeclaration, as: ignored)
            func deliverToCallback() {
                guard let callBack = onFormEditingEventAction else { return }
                let editingEventEquivalent: EditingEvent
                switch event {
                case .saveFailed, .willSave:
                    // There are no deprecated EditingEvent counterparts for
                    // these new Event cases.
                    return
                case .navigationChanged(let pathItem):
                    editingEventEquivalent = .navigationChanged(pathItem)
                case .showOnMapRequested(let feature):
                    editingEventEquivalent = .showOnMapRequested(feature)
                case .discarded:
                    editingEventEquivalent = .discardedEdits(willNavigate: false)
                case .saved:
                    editingEventEquivalent = .savedEdits(willNavigate: false)
                }
                callBack(editingEventEquivalent)
            }
            deliverToCallback()
            onEventAction?(event)
        }
        
        /// Finishes editing the underlying group of feature forms after first evaluating
        /// expressions and confirming there are no attribute errors or invalid geometries.
        func save() {
            taskForSaving = Task {
                guard !isSaving else { return }
                isSaving = true
                defer { isSaving = false }
                
                reportEditingEvent(.willSave)
                
                await evaluateExpressions()
                
                guard !Task.isCancelled else { return }
                
                guard !groupHasErrors else {
                    alertForValidationErrorsIsPresented = true
                    validationErrorVisibilityInternal = .visible
                    reportEditingEvent(.saveFailed(SaveError.validationFailed))
                    return
                }
                
                do {
                    try await group.finishEditing()
                    reportEditingEvent(.saved)
                } catch {
                    finishEditsError = error
                    reportEditingEvent(.saveFailed(SaveError.failedToFinishEditing))
                }
            }
        }
        
        /// Sets the provided form as the ``selectedForm``.
        /// - Parameter form: The form to select.
        /// - Parameter clearHistory: A Boolean value indicating whether the selection
        /// should reset the back stack.
        func select(_ form: FeatureForm, clearHistory: Bool = false) {
            guard let globalID = form.feature.globalID else { return }
            if let model = formModel(id: globalID) {
                select(model, clearHistory: clearHistory)
            }
        }
        
        /// Reports the total error count for a feature form with a underlying feature with a
        /// matching global ID.
        ///
        /// The count is the number of element validation errors on the matching form plus one if
        /// the underlying feature's geometry has been reported invalid.
        /// - Parameter globalID: The global ID of a feature.
        /// - Returns: The error count for the indicated form.
        func totalErrorCount(forFormWithIdentifier globalID: UUID) -> Int {
            formModel(id: globalID)?.errorCount ?? 0
        }
        
        /// A Boolean value indicating whether the alert for unsaved edits is presented.
        var alertForUnsavedEditsIsPresented = false
        
        /// A Boolean value indicating whether the alert for validation errors is presented.
        var alertForValidationErrorsIsPresented = false
        
        /// A Boolean value indicating whether all validation errors on all forms in the group are
        /// visible.
        var allValidationErrorsAreVisible: Bool {
            groupHasErrors
            && (
                validationErrorVisibility == .visible
                || validationErrorVisibilityInternal == .visible
            )
        }
        
        /// A Boolean value indicating whether the back stack is empty and there is a previous
        /// selected form to re-select.
        var canGoBack: Bool {
            backStack.count > 0
        }
        
        /// An error thrown when finishing edits.
        var finishEditsError: (any Error)?
        
        /// A Boolean value indicating if the group has any forms with edits.
        var groupHasEdits: Bool {
            formModels.contains { $0.value.hasAttributeOrGeometryEdits }
        }
        
        /// A Boolean value indicating if the group has any forms with validation errors.
        var groupHasErrors: Bool {
            totalErrorCount > 0
        }
        
        /// A Boolean value that determines whether the view is presented.
        var isPresented: Bool?
        
        /// A Boolean value indicating whether a save is in progress.
        private(set) var isSaving = false
        
        /// A Boolean value indicating whether the underlying group has multiple forms with
        /// edits.
        var multiFormModeIsActive: Bool {
            forms.count > 1
        }
        
        /// The user-provided closure to perform when an ``Event`` occurs.
        var onEventAction: ((Event) -> Void)?
        
        /// The user-provided closure to perform when a new feature form is shown in the
        /// navigation stack.
        ///
        /// Supports deprecated modifier
        /// ``FeatureFormView/onFeatureFormChanged(perform:)``.
        var onFeatureFormChangedAction: ((FeatureForm) -> Void)?
        
        /// The user-provided closure to perform when a ``EditingEvent`` occurs.
        ///
        /// Supports deprecated modifier
        /// ``FeatureFormView/onFormEditingEvent(perform:)``.
        @diagnose(DeprecatedDeclaration, as: ignored)
        var onFormEditingEventAction: ((EditingEvent) -> Void)?
        
        /// The model for the selected form.
        var selectedModel: FormModel? {
            didSet {
                guard let selectedModel else { return }
                onFeatureFormChangedAction?(selectedModel.featureForm)
                selectedModel.evaluateExpressions()
            }
        }
        
        /// The total error count of all forms within the group factoring in the
        /// ``FeatureFormView/GeometryStatus`` of each underlying feature.
        var totalErrorCount: Int {
            formModels.values.map(\.errorCount).reduce(0, +)
        }
        
        // MARK: Private members
        
        /// Creates a new instance of this model and performs initial expression evaluation.
        /// - Parameter group: The group containing the forms to edit.
        private init(group: FeatureFormGroup) {
            self.group = group
            
            // If the group has a single form, select it.
            if group.forms.count == 1, let onlyForm = group.forms.first {
                select(onlyForm)
            }
            
            taskForInitialEvaluation = Task { [weak self] in
                await self?.evaluateExpressions()
            }
        }
        
        /// Creates a new `FormModel` and adds it to the set of models.
        /// - Parameters:
        ///   - form: The form to create a new model for.
        ///   - isAssociation: A Boolean value indicating if the form is being added as a
        ///   result of browsing utility associations.
        /// - Returns: The new model.
        private func addFormModel(
            _ form: FeatureForm,
            isAssociation: Bool = false
        ) -> FormModel? {
            guard let globalID = form.feature.globalID else {
                Logger.featureFormView.error(
                    "Couldn't get GlobalID to make FormModel."
                )
                return nil
            }
            let newModel = FormModel(
                featureForm: form,
                createdViaUtilityAssociation: isAssociation
            )
            formModels[globalID] = newModel
            return newModel
        }
        
        /// Asynchronously evaluates all form expressions in all the feature forms in the group.
        private func evaluateExpressions() async {
            let expressionsEvaluationErrors = try? await group.evaluateExpressions()
            if !(expressionsEvaluationErrors?.isEmpty ?? true) {
                Logger.featureFormView.warning(
                    "Expression evaluation error: \(expressionsEvaluationErrors.debugDescription)"
                )
            }
        }
        
        /// Removes the top of `backStack` and selects it.
        private func popBackStack() {
            guard canGoBack else {
                Logger.featureFormView.warning(
                    "Cannot navigate backwards without history."
                )
                return
            }
            let top = backStack.removeLast()
            select(top, recordNavigation: false)
        }
        
        /// Selects the provided form.
        /// - Parameters:
        ///   - model: The model for the form to select.
        ///   - recordNavigation: A Boolean value indicating whether the selection should
        ///   be tracked in the back stack.
        ///   - clearHistory: A Boolean value indicating whether the selection should reset
        ///   the back stack.
        private func select(
            _ model: FormModel,
            recordNavigation: Bool = true,
            clearHistory: Bool = false
        ) {
            guard model.featureGlobalID != selectedModel?.featureGlobalID else { return }
            if recordNavigation, let selectedModel {
                backStack.append(selectedModel)
            }
            if clearHistory {
                backStack.removeAll()
            }
            selectedModel = model
        }
        
        /// The navigation history of forms in the underlying group.
        ///
        /// As utility associations are browsed and new forms are added to the group this
        /// maintains the order allowing the user to back all the way to the original form if
        /// desired.
        private var backStack = [FormModel]()
        
        /// The async stream of events.
        private let (eventStream, eventStreamContinuation) = AsyncStream.makeStream(of: Event.self)
        
        /// Form view models, keyed by feature global IDs.
        private var formModels: [UUID: FormModel] = [:]
        
        /// The underlying feature form group.
        private let group: FeatureFormGroup
        
        /// The task for discarding edits.
        @ObservationIgnored
        private var taskForDiscarding: Task<Void, Never>?
        
        /// The task for initial expression evaluation.
        @ObservationIgnored
        private var taskForInitialEvaluation: Task<Void, Never>?
        
        /// The task for saving.
        @ObservationIgnored
        private var taskForSaving: Task<Void, Never>?
        
        /// The internally managed validation error visibility.
        private var validationErrorVisibilityInternal = ValidationErrorVisibility.automatic
    }
}

private extension FeatureFormGroup {
    /// Indicates the `SharedTemplateFeatureCreationSet` used to create the
    /// `FeatureFormGroup`. If the group was created using a list of `FeatureForm`s, this will
    /// be `nil`. When not `nil`, the list of feature forms cannot be modified.
    ///
    /// - Warning: This property is for prototype purposes only and will be provided by the SDK.
    var featureCreationSet: SharedTemplateFeatureCreationSet? {
        return nil
    }
}

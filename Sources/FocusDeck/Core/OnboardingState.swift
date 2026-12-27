import Foundation
import SwiftUI

enum OnboardingStep: String, CaseIterable, Identifiable {
    case welcome
    case conceptIntroduction = "concept_introduction"
    case profileSetup = "profile_setup"
    case activitySetup = "activity_setup"
    case planningSetup = "planning_setup"
    case workspaceSetup = "workspace_setup"
    case completion

    var id: String { rawValue }

    var index: Int {
        Self.allCases.firstIndex(of: self) ?? 0
    }

    var isOptional: Bool {
        switch self {
        case .activitySetup, .planningSetup, .workspaceSetup: true
        default: false
        }
    }

    var next: OnboardingStep? {
        let all = Self.allCases
        let i = index + 1
        return i < all.count ? all[i] : nil
    }

    var previous: OnboardingStep? {
        let all = Self.allCases
        let i = index - 1
        return i >= 0 ? all[i] : nil
    }
}

/// Persists onboarding progress independently of SwiftData domain records.
/// Completing onboarding never depends on activity, plan, or workspace counts.
@MainActor @Observable final class OnboardingState {
    static let shared = OnboardingState()

    private static let completedKey = "focusdeck.onboarding.completed"
    private static let currentStepKey = "focusdeck.onboarding.currentStep"
    private static let defaults = UserDefaults.standard

    var isCompleted: Bool {
        didSet { Self.defaults.set(isCompleted, forKey: Self.completedKey) }
    }

    var currentStep: OnboardingStep {
        didSet { Self.defaults.set(currentStep.rawValue, forKey: Self.currentStepKey) }
    }

    var isPreviewMode = false

    private init() {
        self.isCompleted = Self.defaults.bool(forKey: Self.completedKey)
        let savedRaw = Self.defaults.string(forKey: Self.currentStepKey) ?? ""
        self.currentStep = OnboardingStep(rawValue: savedRaw) ?? .welcome
    }

    func goNext() {
        if let next = currentStep.next {
            currentStep = next
        } else {
            complete()
        }
    }

    func goBack() {
        if let prev = currentStep.previous {
            currentStep = prev
        }
    }

    func complete() {
        isPreviewMode = false
        currentStep = .completion
        isCompleted = true
    }

    func exitWithoutCompleting() {
        isPreviewMode = false
        isCompleted = true
    }

    func reset() {
        isPreviewMode = false
        currentStep = .welcome
        isCompleted = false
    }
}

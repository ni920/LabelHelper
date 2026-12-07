import Foundation
import LabelCore

func runGuidedShippingTests() throws {
    func check(_ value: Bool, _ message: String) throws {
        if !value { throw NSError(domain: "GuidedShipping", code: 1, userInfo: [NSLocalizedDescriptionKey: message]) }
    }
    var journey = GuidedShippingJourney()
    journey.advance(); journey.back()
    try check(journey.task == nil && journey.step == nil, "Home navigation must remain bounded")
    journey.choose(.letter)
    journey.advance()
    journey.receivePostage()
    try check(journey.task == .letter && journey.step == .recipient && journey.nextStep == nil,
              "Refilling stock must preserve the single letter review screen")
    let id = UUID()
    journey.receiveParcel(id)
    try check(journey.task == .parcel && journey.step == .review && journey.parcelJobID == id, "Imported parcel must review the actual job")
    journey.back()
    try check(journey.step == .parcelFile && journey.parcelJobID == id, "Replacing a parcel must retain the previous selection until imported")
    journey.receivePostage()
    try check(journey.task == .postage && journey.step == .postageSelection && journey.parcelJobID == nil, "Postage import must discard unrelated parcel navigation")
    journey.advance()
    try check(journey.step == .review && journey.nextStep == nil, "Postage selection must proceed directly to review")
    journey.goBack(to: .postageSelection)
    journey.goBack(to: .review)
    journey.goBack(to: .recipient)
    try check(journey.step == .postageSelection, "Correction must not skip ahead or enter a different task")
    journey.choose(.letter)
    try check(journey.index == 0 && journey.parcelJobID == nil, "Task switch must reset step and parcel reference")
    journey.back()
    try check(journey.task == nil, "Back from first step must return home")
}

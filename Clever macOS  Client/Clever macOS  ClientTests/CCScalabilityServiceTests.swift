import Testing
@testable import Clever_macOS__Client

/// Unit tests for `CCScalabilityService`. Network-dependent tests are not
/// ported because `CCHTTPClient` is not protocol-driven on iOS or macOS;
/// only the pure-logic helpers (merge, validation, presets, cost
/// estimation, strategy detection) are exercised here.
@Suite("CCScalabilityService Tests")
struct CCScalabilityServiceTests {

    // MARK: - Test Cases from clever-tools scale.spec.js

    /// Setting `minFlavor` to a value greater than the current `maxFlavor`
    /// should auto-bump `maxFlavor` up to match.
    @Test("Scale up max scalability")
    func scaleUpMaxScalability() {
        let instance = CCInstanceConfig(minFlavor: "S", maxFlavor: "S", minInstances: 5, maxInstances: 5)
        let params = CCScalabilityParams(minFlavor: "M")
        let result = CCScalabilityService.mergeScalabilityParameters(params, instance: instance)
        #expect(result.minFlavor == "M", "minFlavor should be set to M")
        #expect(result.maxFlavor == "M", "maxFlavor should be adjusted to M")
        #expect(result.minInstances == 5, "minInstances should remain unchanged")
        #expect(result.maxInstances == 5, "maxInstances should remain unchanged")
    }

    /// Setting `maxFlavor` below the current `minFlavor` should auto-drop
    /// `minFlavor` down (because the caller didn't explicitly set it).
    @Test("Scale down min scalability")
    func scaleDownMinScalability() {
        let instance = CCInstanceConfig(minFlavor: "S", maxFlavor: "S", minInstances: 5, maxInstances: 5)
        let params = CCScalabilityParams(maxFlavor: "XS")
        let result = CCScalabilityService.mergeScalabilityParameters(params, instance: instance)
        #expect(result.minFlavor == "XS", "minFlavor should be adjusted to XS")
        #expect(result.maxFlavor == "XS", "maxFlavor should be set to XS")
        #expect(result.minInstances == 5, "minInstances should remain unchanged")
        #expect(result.maxInstances == 5, "maxInstances should remain unchanged")
    }

    /// Setting `minInstances` above current `maxInstances` should auto-bump
    /// `maxInstances` to match.
    @Test("Augment max instances")
    func augmentMaxInstances() {
        let instance = CCInstanceConfig(minFlavor: "S", maxFlavor: "S", minInstances: 5, maxInstances: 5)
        let params = CCScalabilityParams(minInstances: 6)
        let result = CCScalabilityService.mergeScalabilityParameters(params, instance: instance)
        #expect(result.minFlavor == "S", "minFlavor should remain unchanged")
        #expect(result.maxFlavor == "S", "maxFlavor should remain unchanged")
        #expect(result.minInstances == 6, "minInstances should be set to 6")
        #expect(result.maxInstances == 6, "maxInstances should be adjusted to 6")
    }

    /// Setting `maxInstances` below current `minInstances` should auto-drop
    /// `minInstances`.
    @Test("Diminish min instances")
    func diminishMinInstances() {
        let instance = CCInstanceConfig(minFlavor: "S", maxFlavor: "S", minInstances: 5, maxInstances: 5)
        let params = CCScalabilityParams(maxInstances: 4)
        let result = CCScalabilityService.mergeScalabilityParameters(params, instance: instance)
        #expect(result.minFlavor == "S", "minFlavor should remain unchanged")
        #expect(result.maxFlavor == "S", "maxFlavor should remain unchanged")
        #expect(result.minInstances == 4, "minInstances should be adjusted to 4")
        #expect(result.maxInstances == 4, "maxInstances should be set to 4")
    }

    // MARK: - Additional Edge Cases

    @Test("Both min and max flavor set explicitly")
    func bothMinMaxFlavorSet() {
        let instance = CCInstanceConfig(minFlavor: "S", maxFlavor: "S", minInstances: 1, maxInstances: 1)
        let params = CCScalabilityParams(minFlavor: "M", maxFlavor: "L")
        let result = CCScalabilityService.mergeScalabilityParameters(params, instance: instance)
        #expect(result.minFlavor == "M", "minFlavor should be set to M")
        #expect(result.maxFlavor == "L", "maxFlavor should be set to L")
    }

    @Test("Both min and max instances set explicitly")
    func bothMinMaxInstancesSet() {
        let instance = CCInstanceConfig(minFlavor: "S", maxFlavor: "S", minInstances: 1, maxInstances: 1)
        let params = CCScalabilityParams(minInstances: 2, maxInstances: 5)
        let result = CCScalabilityService.mergeScalabilityParameters(params, instance: instance)
        #expect(result.minInstances == 2, "minInstances should be set to 2")
        #expect(result.maxInstances == 5, "maxInstances should be set to 5")
    }

    @Test("Complex scenario with all parameters")
    func complexScenario() {
        let instance = CCInstanceConfig(minFlavor: "XS", maxFlavor: "M", minInstances: 2, maxInstances: 8)
        let params = CCScalabilityParams(minFlavor: "S", maxFlavor: "L", minInstances: 3, maxInstances: 10)
        let result = CCScalabilityService.mergeScalabilityParameters(params, instance: instance)
        #expect(result.minFlavor == "S", "minFlavor should be set to S")
        #expect(result.maxFlavor == "L", "maxFlavor should be set to L")
        #expect(result.minInstances == 3, "minInstances should be set to 3")
        #expect(result.maxInstances == 10, "maxInstances should be set to 10")
    }

    // MARK: - Validation Tests

    @Test("Validate scalability parameters")
    func validateScalabilityParams() {
        let validParams = CCScalabilityParams(minFlavor: "S", maxFlavor: "M", minInstances: 1, maxInstances: 3)
        let validResult = CCScalabilityService.validateScalabilityParams(validParams)
        #expect(validResult.isValid, "Valid params should pass validation")
        #expect(validResult.errors.isEmpty, "Valid params should have no errors")

        let invalidFlavor = CCScalabilityParams(minFlavor: "M", maxFlavor: "S")
        let flavorResult = CCScalabilityService.validateScalabilityParams(invalidFlavor)
        #expect(!flavorResult.isValid, "Invalid flavor relationship should fail validation")
        #expect(flavorResult.errors.contains("min-flavor can't be a greater flavor than max-flavor"))

        let invalidInstance = CCScalabilityParams(minInstances: 5, maxInstances: 3)
        let instanceResult = CCScalabilityService.validateScalabilityParams(invalidInstance)
        #expect(!instanceResult.isValid, "Invalid instance relationship should fail validation")
        #expect(instanceResult.errors.contains("min-instances can't be greater than max-instances"))

        let emptyParams = CCScalabilityParams()
        let emptyResult = CCScalabilityService.validateScalabilityParams(emptyParams)
        #expect(!emptyResult.isValid, "Empty params should fail validation")
        #expect(emptyResult.errors.contains("You should provide at least 1 option"))
    }

    @Test("Flavor comparison helpers")
    func flavorComparison() {
        #expect(CCFlavor.flavorIndex("pico") == 0)
        #expect(CCFlavor.flavorIndex("nano") == 1)
        #expect(CCFlavor.flavorIndex("XS") == 2)
        #expect(CCFlavor.flavorIndex("S") == 3)
        #expect(CCFlavor.flavorIndex("M") == 4)
        #expect(CCFlavor.flavorIndex("L") == 5)
        #expect(CCFlavor.flavorIndex("XL") == 6)
        #expect(CCFlavor.flavorIndex("2XL") == 7)
        #expect(CCFlavor.flavorIndex("3XL") == 8)

        #expect(CCFlavor.isFlavorGreater("M", than: "S"))
        #expect(!CCFlavor.isFlavorGreater("S", than: "M"))
        #expect(!CCFlavor.isFlavorGreater("S", than: "S"))

        #expect(CCFlavor.isValidFlavor("S"))
        #expect(CCFlavor.isValidFlavor("3XL"))
        #expect(!CCFlavor.isValidFlavor("Invalid"))
        #expect(!CCFlavor.isValidFlavor(""))
    }

    @Test("Preset functionality")
    func presets() {
        let presets = CCScalabilityService.getDefaultPresets()
        #expect(presets.count > 0, "Should have default presets")

        let categories = Set(presets.map { $0.category })
        #expect(categories.contains(.development))
        #expect(categories.contains(.production))
        #expect(categories.contains(.costOptimized))

        let devPreset = presets.first { $0.category == .development }
        #expect(devPreset != nil)
        #expect(devPreset?.configuration.strategy == .fixed)
    }

    @Test("Cost calculation")
    func costCalculation() {
        let config = CCScalabilityConfig(
            strategy: .horizontal,
            flavorScaling: CCFlavorScaling(minFlavor: "S", maxFlavor: "M", enabled: false),
            instanceScaling: CCInstanceScaling(minInstances: 1, maxInstances: 3, enabled: true)
        )
        let cost = CCScalabilityService.calculateScalingCost(config)
        #expect(cost.monthlyMin > 0, "Should calculate minimum cost")
        #expect(cost.monthlyMax > cost.monthlyMin, "Max cost should be greater than min")
        #expect(cost.currency == "EUR", "Should use EUR currency")
        #expect(cost.breakdown.keys.contains("min_cost"))
        #expect(cost.breakdown.keys.contains("max_cost"))
    }

    @Test("Scaling strategy detection")
    func scalingStrategyDetection() {
        let fixedConfig = CCScalabilityConfig(
            strategy: .fixed,
            flavorScaling: CCFlavorScaling(enabled: false),
            instanceScaling: CCInstanceScaling(enabled: false)
        )
        #expect(CCScalabilityService.detectScalingStrategy(fixedConfig) == .fixed)

        let horizontalConfig = CCScalabilityConfig(
            strategy: .horizontal,
            flavorScaling: CCFlavorScaling(enabled: false),
            instanceScaling: CCInstanceScaling(enabled: true)
        )
        #expect(CCScalabilityService.detectScalingStrategy(horizontalConfig) == .horizontal)

        let verticalConfig = CCScalabilityConfig(
            strategy: .vertical,
            flavorScaling: CCFlavorScaling(enabled: true),
            instanceScaling: CCInstanceScaling(enabled: false)
        )
        #expect(CCScalabilityService.detectScalingStrategy(verticalConfig) == .vertical)

        let fullAutoConfig = CCScalabilityConfig(
            strategy: .fullAuto,
            flavorScaling: CCFlavorScaling(enabled: true),
            instanceScaling: CCInstanceScaling(enabled: true)
        )
        #expect(CCScalabilityService.detectScalingStrategy(fullAutoConfig) == .fullAuto)
    }
}

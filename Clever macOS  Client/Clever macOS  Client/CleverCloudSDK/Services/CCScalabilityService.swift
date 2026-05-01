import Foundation

/// Service for managing application scalability — pure logic helpers,
/// no HTTP. Mirrors the clever-tools `setScalability` decision tree so
/// callers can reuse the same merge/validation rules in the UI before
/// hitting the network.
public nonisolated final class CCScalabilityService: Sendable {

    // MARK: - Core mergeScalabilityParameters Implementation

    /// Merge scalability parameters with existing instance configuration.
    /// Exact port of clever-tools `mergeScalabilityParameters`.
    public static func mergeScalabilityParameters(_ params: CCScalabilityParams, instance: CCInstanceConfig) -> CCInstanceConfig {
        let flavors = CCFlavor.availableFlavorNames
        var updated = instance

        // minFlavor — auto-bump maxFlavor up if the new min exceeds it.
        if let newMin = params.minFlavor {
            updated.minFlavor = newMin
            if let minIdx = flavors.firstIndex(of: updated.minFlavor),
               let maxIdx = flavors.firstIndex(of: updated.maxFlavor),
               minIdx > maxIdx {
                updated.maxFlavor = updated.minFlavor
            }
        }

        // maxFlavor — auto-drop minFlavor down if not explicitly set.
        if let newMax = params.maxFlavor {
            updated.maxFlavor = newMax
            if let minIdx = flavors.firstIndex(of: updated.minFlavor),
               let maxIdx = flavors.firstIndex(of: updated.maxFlavor),
               minIdx > maxIdx,
               params.minFlavor == nil {
                updated.minFlavor = updated.maxFlavor
            }
        }

        // minInstances
        if let newMin = params.minInstances {
            updated.minInstances = newMin
            if updated.minInstances > updated.maxInstances {
                updated.maxInstances = updated.minInstances
            }
        }

        // maxInstances
        if let newMax = params.maxInstances {
            updated.maxInstances = newMax
            if updated.minInstances > updated.maxInstances,
               params.minInstances == nil {
                updated.minInstances = updated.maxInstances
            }
        }

        return updated
    }

    // MARK: - Validation Logic

    /// Validate a full scalability config (used by the UI before submitting).
    public static func validateScalabilityConfig(_ config: CCScalabilityConfig) -> CCValidationResult {
        var errors: [String] = []
        var warnings: [String] = []

        if let minFlavor = config.flavorScaling.minFlavor,
           let maxFlavor = config.flavorScaling.maxFlavor {
            let flavors = CCFlavor.availableFlavorNames
            if let minIdx = flavors.firstIndex(of: minFlavor),
               let maxIdx = flavors.firstIndex(of: maxFlavor),
               minIdx > maxIdx {
                errors.append("min-flavor can't be a greater flavor than max-flavor")
            }
        }

        if let minInstances = config.instanceScaling.minInstances,
           let maxInstances = config.instanceScaling.maxInstances {
            if minInstances > maxInstances {
                errors.append("min-instances can't be greater than max-instances")
            }
        }

        if let maxInstances = config.instanceScaling.maxInstances {
            if maxInstances > config.constraints.maxAllowedInstances {
                errors.append("max-instances can't be greater than \(config.constraints.maxAllowedInstances)")
            }
        }

        switch config.strategy {
        case .fixed:
            if config.flavorScaling.enabled && config.instanceScaling.enabled {
                warnings.append("Fixed strategy with both flavor and instance scaling enabled")
            }
        case .horizontal:
            if config.flavorScaling.enabled {
                warnings.append("Horizontal strategy with flavor scaling enabled")
            }
        case .vertical:
            if config.instanceScaling.enabled {
                warnings.append("Vertical strategy with instance scaling enabled")
            }
        case .fullAuto:
            if !config.flavorScaling.enabled && !config.instanceScaling.enabled {
                warnings.append("Full-auto strategy with no scaling enabled")
            }
        }

        return CCValidationResult(isValid: errors.isEmpty, errors: errors, warnings: warnings)
    }

    /// Validate scalability parameters following clever-tools `validateOptions`.
    public static func validateScalabilityParams(_ params: CCScalabilityParams) -> CCValidationResult {
        var errors: [String] = []
        let warnings: [String] = []

        if params.minFlavor == nil && params.maxFlavor == nil &&
           params.minInstances == nil && params.maxInstances == nil {
            errors.append("You should provide at least 1 option")
        }

        if let minFlavor = params.minFlavor,
           let maxFlavor = params.maxFlavor {
            let flavors = CCFlavor.availableFlavorNames
            if let minIdx = flavors.firstIndex(of: minFlavor),
               let maxIdx = flavors.firstIndex(of: maxFlavor),
               minIdx > maxIdx {
                errors.append("min-flavor can't be a greater flavor than max-flavor")
            }
        }

        if let minInstances = params.minInstances,
           let maxInstances = params.maxInstances {
            if minInstances > maxInstances {
                errors.append("min-instances can't be greater than max-instances")
            }
        }

        if let minFlavor = params.minFlavor, !CCFlavor.availableFlavorNames.contains(minFlavor) {
            errors.append("Invalid min-flavor: \(minFlavor)")
        }
        if let maxFlavor = params.maxFlavor, !CCFlavor.availableFlavorNames.contains(maxFlavor) {
            errors.append("Invalid max-flavor: \(maxFlavor)")
        }
        if let minInstances = params.minInstances, minInstances < 1 {
            errors.append("min-instances must be at least 1")
        }
        if let maxInstances = params.maxInstances, maxInstances < 1 {
            errors.append("max-instances must be at least 1")
        }

        return CCValidationResult(isValid: errors.isEmpty, errors: errors, warnings: warnings)
    }

    // MARK: - Preset Management

    /// Default scalability presets bundled with the SDK.
    public static func getDefaultPresets() -> [CCScalabilityPreset] {
        return [
            CCScalabilityPreset(
                id: "dev-fixed",
                name: "Development Fixed",
                description: "Fixed single instance for development",
                category: .development,
                configuration: CCScalabilityConfig(
                    strategy: .fixed,
                    flavorScaling: CCFlavorScaling(minFlavor: "S", maxFlavor: "S", enabled: false),
                    instanceScaling: CCInstanceScaling(minInstances: 1, maxInstances: 1, enabled: false)
                ),
                applicableTypes: ["node", "php", "python", "ruby"],
                tags: ["development", "single-instance"]
            ),
            CCScalabilityPreset(
                id: "staging-horizontal",
                name: "Staging Horizontal",
                description: "Horizontal scaling for staging environment",
                category: .staging,
                configuration: CCScalabilityConfig(
                    strategy: .horizontal,
                    flavorScaling: CCFlavorScaling(minFlavor: "S", maxFlavor: "S", enabled: false),
                    instanceScaling: CCInstanceScaling(minInstances: 1, maxInstances: 3, enabled: true)
                ),
                applicableTypes: ["node", "php", "python", "ruby", "java"],
                tags: ["staging", "horizontal-scaling"]
            ),
            CCScalabilityPreset(
                id: "prod-full-auto",
                name: "Production Full Auto",
                description: "Full auto-scaling for production workloads",
                category: .production,
                configuration: CCScalabilityConfig(
                    strategy: .fullAuto,
                    flavorScaling: CCFlavorScaling(minFlavor: "S", maxFlavor: "L", enabled: true),
                    instanceScaling: CCInstanceScaling(minInstances: 2, maxInstances: 10, enabled: true)
                ),
                applicableTypes: ["node", "php", "python", "ruby", "java", "go"],
                tags: ["production", "auto-scaling", "high-availability"]
            ),
            CCScalabilityPreset(
                id: "high-traffic",
                name: "High Traffic",
                description: "Optimized for high traffic applications",
                category: .highTraffic,
                configuration: CCScalabilityConfig(
                    strategy: .fullAuto,
                    flavorScaling: CCFlavorScaling(minFlavor: "M", maxFlavor: "2XL", enabled: true),
                    instanceScaling: CCInstanceScaling(minInstances: 3, maxInstances: 20, enabled: true)
                ),
                applicableTypes: ["node", "php", "python", "ruby", "java", "go"],
                tags: ["high-traffic", "performance", "auto-scaling"]
            ),
            CCScalabilityPreset(
                id: "cost-optimized",
                name: "Cost Optimized",
                description: "Optimized for cost efficiency",
                category: .costOptimized,
                configuration: CCScalabilityConfig(
                    strategy: .horizontal,
                    flavorScaling: CCFlavorScaling(minFlavor: "XS", maxFlavor: "S", enabled: false),
                    instanceScaling: CCInstanceScaling(minInstances: 1, maxInstances: 5, enabled: true)
                ),
                applicableTypes: ["node", "php", "python", "ruby", "static"],
                tags: ["cost-optimized", "small-instances"]
            ),
        ]
    }

    // MARK: - Cost Estimation

    /// Estimate monthly cost based on flavor pricing.
    public static func calculateScalingCost(_ config: CCScalabilityConfig) -> CCCostEstimate {
        let flavorPricing: [String: Double] = [
            "pico": 0.0, "nano": 0.0,
            "XS": 0.3, "S": 0.6, "M": 1.7,
            "L": 3.4, "XL": 6.9,
            "2XL": 13.8, "3XL": 27.5,
        ]

        let minFlavorCost = flavorPricing[config.flavorScaling.minFlavor ?? "S"] ?? 0.6
        let maxFlavorCost = flavorPricing[config.flavorScaling.maxFlavor ?? "S"] ?? 0.6

        let minInstances = config.instanceScaling.minInstances ?? 1
        let maxInstances = config.instanceScaling.maxInstances ?? 1

        let monthlyMin = minFlavorCost * Double(minInstances) * 24 * 30
        let monthlyMax = maxFlavorCost * Double(maxInstances) * 24 * 30

        let breakdown: [String: Double] = [
            "min_cost": monthlyMin,
            "max_cost": monthlyMax,
            "min_instances": Double(minInstances),
            "max_instances": Double(maxInstances),
        ]

        return CCCostEstimate(
            monthlyMin: monthlyMin,
            monthlyMax: monthlyMax,
            currency: "EUR",
            breakdown: breakdown
        )
    }

    // MARK: - Scaling Strategy Detection

    /// Detect the scaling strategy from a flavor/instance scaling config.
    public static func detectScalingStrategy(_ config: CCScalabilityConfig) -> ScalingStrategy {
        switch (config.flavorScaling.enabled, config.instanceScaling.enabled) {
        case (false, false): return .fixed
        case (false, true): return .horizontal
        case (true, false): return .vertical
        case (true, true): return .fullAuto
        }
    }
}

"""
    EMB.check_node(n::CO2Source, 𝒯, modeltype::EnergyModel, check_timeprofiles::Bool)

This method checks that a [`CO2Source`](@ref) node is valid.

It reuses the standard checks of a [`Source`](@extref EnergyModelsBase.Source) node through
calling the function
[`EMB.check_node_default`](@extref EnergyModelsBase.check_node_default), but adds an
additional check on the data.

## Checks
 - The field `cap` is required to be non-negative.
 - The values of the dictionary `output` are required to be non-negative.
 - The value of the field `opex_fixed` is required to be non-negative and
   accessible through a `StrategicPeriod` as outlined in the function
   `check_fixed_opex(n, 𝒯ᴵⁿᵛ, check_timeprofiles)`.
 - The field `data` does not include [`CaptureData`](@extref EnergyModelsBase.CaptureData).
"""
function EMB.check_node(n::CO2Source, 𝒯, modeltype::EnergyModel, check_timeprofiles::Bool)

    EMB.check_node_default(n, 𝒯, modeltype, check_timeprofiles)
    @assert_or_log(
        !any(typeof.(node_data(n)) .<: CaptureData),
        "The `data` cannot include a `CaptureData`."
    )
end

"""
    EMB.check_node(n::CO2Storage, 𝒯, modeltype::EnergyModel, check_timeprofiles::Bool)

This method checks that a [`CO2Storage`](@ref) node is valid.

It reuses the standard checks of a [`Storage`](@extref EnergyModelsBase.Storage) node
through calling the function
[`EMB.check_node_default`](@extref EnergyModelsBase.check_node_default), but adds
additional checks on the data and the storage behavior.

## Checks
 - The fields `charge` and `level` are required to have non-negative capacities and the
   resource `stor_res` is required to be an input, as outlined in the function
   `check_node_default`.
 - The field `data` does not include [`EmissionsData`](@extref EnergyModelsBase.EmissionsData),
   which includes all [`CaptureData`](@extref EnergyModelsBase.CaptureData).
 - A warning is given if the storage behavior is
   [`AccumulatingEmissions`](@extref EnergyModelsBase.AccumulatingEmissions), as the level
   is then not carried over to the next strategic period. The default
   [`AccumulatingStrategic`](@ref EnergyModelsCO2.AccumulatingStrategic) should be used.
"""
function EMB.check_node(n::CO2Storage, 𝒯, modeltype::EnergyModel, check_timeprofiles::Bool)

    EMB.check_node_default(n, 𝒯, modeltype, check_timeprofiles)
    if isa(n, CO2Storage{AccumulatingEmissions})
        @warn(
            "`AccumulatingEmissions` is not the preferred storage behavior of a " *
            "`CO2Storage`, as the level is not carried over to the next strategic " *
            "period. Use the default `AccumulatingStrategic` instead.",
            maxlog = 1
        )
    end
    @assert_or_log(
        !any(isa.(node_data(n), EmissionsData)),
        "The `data` cannot include an `EmissionsData`, including any `CaptureData`."
    )
end

"""
    EMB.check_node(n::NetworkNodeWithRetrofit, 𝒯, modeltype::EnergyModel, check_timeprofiles::Bool)

This method checks that a [`NetworkNodeWithRetrofit`](@ref) node is valid.

It reuses the standard checks of a `NetworkNode` through calling the function
[`EMB.check_node_default`](@extref EnergyModelsBase.check_node_default), but adds
additional checks on the data.

## Checks
 - The field `cap` is required to be non-negative.
 - The values of the dictionaries `input` and `output` are required to be non-negative.
 - The value of the field `opex_fixed` is required to be non-negative and
   accessible through a `StrategicPeriod` as outlined in the function
   `check_fixed_opex(n, 𝒯ᴵⁿᵛ, check_timeprofiles)`.
 - The field `data` includes at least one
   [`CaptureData`](@extref EnergyModelsBase.CaptureData).
 - The field `data` does not include [`CaptureFlueGas`](@ref), as it is only implemented
   for a [`CCSRetroFit`](@ref).
"""
function EMB.check_node(
    n::NetworkNodeWithRetrofit,
    𝒯,
    modeltype::EnergyModel,
    check_timeprofiles::Bool,
)

    EMB.check_node_default(n, 𝒯, modeltype, check_timeprofiles)
    @assert_or_log(
        any(isa.(node_data(n), CaptureData)),
        "The `data` must include a `CaptureData`."
    )
    @assert_or_log(
        !any(isa.(node_data(n), CaptureFlueGas)),
        "The `data` cannot include a `CaptureFlueGas`, as it is only implemented for a " *
        "`CCSRetroFit`."
    )
end

"""
    EMB.check_node(n::CCSRetroFit, 𝒯, modeltype::EnergyModel, check_timeprofiles::Bool)

This method checks that a [`CCSRetroFit`](@ref) node is valid.

It reuses the standard checks of a `NetworkNode` through calling the function
[`EMB.check_node_default`](@extref EnergyModelsBase.check_node_default), but adds
additional checks on the data and the outputs.

## Checks
 - The field `cap` is required to be non-negative.
 - The values of the dictionaries `input` and `output` are required to be non-negative.
 - The value of the field `opex_fixed` is required to be non-negative and
   accessible through a `StrategicPeriod` as outlined in the function
   `check_fixed_opex(n, 𝒯ᴵⁿᵛ, check_timeprofiles)`.
 - The field `data` includes at least one
   [`CaptureData`](@extref EnergyModelsBase.CaptureData).
 - The field `output` includes the CO₂ instance of the `modeltype`. The value is irrelevant.
"""
function EMB.check_node(n::CCSRetroFit, 𝒯, modeltype::EnergyModel, check_timeprofiles::Bool)

    EMB.check_node_default(n, 𝒯, modeltype, check_timeprofiles)
    @assert_or_log(
        any(isa.(node_data(n), CaptureData)),
        "The `data` must include a `CaptureData`."
    )
    @assert_or_log(
        co2_instance(modeltype) ∈ outputs(n),
        "The CO₂ instance of the `modeltype` must be included in `output`."
    )
end

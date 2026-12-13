function EMInp.create_emission_data(
    data_type::Type{CaptureFlueGas},
    element_type,
    node_data::Dict,
    case_data::AbstractCaseData,
    modeltype::EnergyModel,
)
    # Extract the time structure and the resources
    𝒯 = get_time_struct(case_data)
    𝒫 = get_products(case_data)
    dir_data = data_path(case_data)

    # Create the emission data, with process emissions only if they are specified
    if haskey(node_data, "emissions_process")
        return CaptureFlueGas(
            Dict{ResourceEmit,TimeProfile}(
                resource_dict(Dict(node_data["emissions_process"]), 𝒫, 𝒯, dir_data),
            ),
            Float64(node_data["emissions_CO2_capture"]),
        )
    else
        return CaptureFlueGas(Float64(node_data["emissions_CO2_capture"]))
    end
end

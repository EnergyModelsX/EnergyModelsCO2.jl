function EMInp.create_single_node(
    node_type::Type{CO2Storage},
    id,
    node_data::Dict,
    case_data::AbstractCaseData,
    storyline::AbstractStoryline,
    modeltype::EnergyModel,
)
    # Extract the time structure and the resources
    𝒯 = get_time_struct(case_data)
    𝒫 = get_products(case_data)
    dir_data = data_path(case_data)

    # Identify the storage behavior, `AccumulatingStrategic` if it is not specified
    if haskey(node_data, "storage_behavior")
        stor_behavior = EMInp.map_type(STORAGEBEHAVIOR_MAP, node_data, "storage_behavior")
    else
        stor_behavior = EMCO2.AccumulatingStrategic
    end

    # Create the node
    return CO2Storage{stor_behavior}(
        id,
        get_stor_params("charge", node_data, dir_data, 𝒯, storyline),
        get_stor_params("level", node_data, dir_data, 𝒯, storyline),
        match_resource(node_data["resource_stored"], 𝒫),
        resource_dict(Dict(node_data["input"]), 𝒫),
        create_data(node_type, node_data, case_data, modeltype),
    )
end
function EMInp.create_single_node(
    node_type::Union{Type{RefNetworkNodeRetrofit},Type{CCSRetroFit}},
    id,
    node_data::Dict,
    case_data::AbstractCaseData,
    storyline::AbstractStoryline,
    modeltype::EnergyModel,
)
    # Extract the time structure and the resources
    𝒯 = get_time_struct(case_data)
    𝒫 = get_products(case_data)
    dir_data = data_path(case_data)

    # Create the node
    return node_type(
        id,
        time_profile(node_data["capacity"], 𝒯, dir_data),
        time_profile(node_data["OPEX_variable"], 𝒯, dir_data),
        time_profile(node_data["OPEX_fixed"], 𝒯, dir_data),
        resource_dict(Dict(node_data["input"]), 𝒫),
        resource_dict(Dict(node_data["output"]), 𝒫),
        match_resource(node_data["resource_co2_proxy"], 𝒫),
        create_data(node_type, node_data, case_data, modeltype),
    )
end

using Pkg
# Activate the local environment including EnergyModelsCO2, EnergyModelsInputs, and HiGHS
Pkg.activate(@__DIR__)
# Use dev version if run as part of tests
haskey(ENV, "EMX_TEST") && Pkg.develop(path = joinpath(@__DIR__, ".."))
# Install the dependencies.
Pkg.instantiate()

# Import the required packages
using EnergyModelsBase
using EnergyModelsCO2
using EnergyModelsInputs
using HiGHS
using JuMP
using PrettyTables
using TimeStruct

"""
    generate_ccs_retrofit_input_example_data()

Generate the data for the CO₂ capture retrofit example of `ccs_retrofit.jl` from the input
files in the folder `data/ccs_retrofit/Default`. The case file `case_retrofit.yml` contains
a natural gas source, a CCGT power plant (`RefNetworkNodeRetrofit`), a CO₂ capture unit
(`CCSRetroFit`), a `CO2Storage`, and an electricity demand. The links use the anchor
`default_direct` of the file `techs.yml`.

100 % of the CO₂ emissions from the CCGT are routed to the CO₂ capture unit in which 90 % of
said CO₂ emissions are captured. In addition, the capture unit requires 1 MWh NG/t CO₂ input
of which also 90 % is captured.
"""
function generate_ccs_retrofit_input_example_data()
    @info "Generate case data from input files - CO₂ retrofit example"

    # Variables for the individual entries of the time structure
    op_duration = 2 # Each operational period has a duration of 2 h
    op_number = 4   # There are in total 4 operational periods in each strategic period
    operational_periods = SimpleTimes(op_number, op_duration)

    # The total time within a strategic period is given by 8760 h
    # This implies that the individual operational period are scaled:
    # Each operational period is scaled with a factor of 8760/2/4 = 1095
    op_per_strat = 8760

    # Creation of the time structure
    sp_duration = 10    # Each strategic period has a duration of 10 a
    sp_number = 2       # There are in total 2 strategic periods
    T = TwoLevel(sp_number, sp_duration, operational_periods; op_per_strat)

    # Read the resources, the model type, the nodes, and the links from the input files
    datafolder = joinpath(@__DIR__, "data", "ccs_retrofit")
    case, model = setup_case(datafolder, OperationalModel, T, BaseCase("case_retrofit"))
    return case, model
end

# Generate the case and model data and run the model
case, model = generate_ccs_retrofit_input_example_data()
optimizer = optimizer_with_attributes(HiGHS.Optimizer, MOI.Silent() => true)
m = run_model(case, model, optimizer)

"""
    process_ccs_retrofit_input_results(m, case)

Function for processing the results to be represented in a table afterwards.
"""
function process_ccs_retrofit_input_results(m, case)
    # Extract the nodes and the resources from the data through their ids
    𝒩 = get_nodes(case)
    ccgt = match_node("ccgt", 𝒩)
    ccs = match_node("ccs_unit", 𝒩)
    𝒫 = get_products(case)
    CO2 = match_resource("CO2", 𝒫)
    CO2_proxy = match_resource("CO2_proxy", 𝒫)
    ng = match_resource("NG", 𝒫)

    ccgt_out = sort(                    # Outlet CO₂ flow from the CCGT
        JuMP.Containers.rowtable(
            value,
            m[:flow_out][ccgt, :, CO2_proxy];
            header = [:t, :outlet],
        ),
        by = x -> x.t,
    )
    ccs_in = sort(                      # Inlet natural gas flow to the CO₂ capture unit
        JuMP.Containers.rowtable(
            value,
            m[:flow_in][ccs, :, ng];
            header = [:t, :inlet],
        ),
        by = x -> x.t,
    )
    ccs_out = sort(                     # Outlet CO₂ flow from the CO₂ capture unit
        JuMP.Containers.rowtable(
            value,
            m[:flow_out][ccs, :, CO2];
            header = [:t, :outlet],
        ),
        by = x -> x.t,
    )

    # Set up the individual named tuples as a single named tuple
    table = [
        (
            t = repr(con_1.t),
            ccgt_CO2_out = round(Int64, con_1.outlet),
            ccs_ng_in = round(Int64, con_2.inlet),
            ccs_CO2_out = round(con_3.outlet; digits = 2),
        ) for (con_1, con_2, con_3) ∈ zip(ccgt_out, ccs_in, ccs_out)
    ]
    return table
end

# Display some results
table = process_ccs_retrofit_input_results(m, case)

@info(
    "Individual results from the flow balances:\n" *
    "The results show that the CO₂ capture node requires 1 MWh NG/t CO₂. The total\n" *
    "captured CO₂ is larger than the inlet flow to the CCS node as we also capture\n" *
    "CO₂ from the natural gas feed corresponding to 0.2 x 166 = 33.2.\n" *
    "The final capture rate of 90 % is then applied to both CO₂ streams."
)
pretty_table(table)

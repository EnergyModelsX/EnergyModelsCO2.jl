# Declare all resources of the case
power = ResourceCarrier("Power", 0.0)
co2 = ResourceEmit("CO₂", 1.0)

"""
    co2_src_case(; kwargs...)

Create the `Case` and `modeltype` for the `CO2Source` tests. The node supplies CO₂ to one
sink and, through the conversion value 0.5, power to a second sink. Both demands vary
between the operational and the strategic periods, and the capacity of the node is below
the peak demand in some periods. The node therefore uses the maximum of the CO₂ demand and
twice the power demand, limited by its capacity. As `co2` is the CO₂ instance of the
`modeltype`, the case shows that the CO₂ outlet is constrained by the node itself.
"""
function co2_src_case(;
    𝒯 = TwoLevel(2, 1, SimpleTimes([1, 1, 2, 2, 2]); op_per_strat = 8.0),
    cap = StrategicProfile([
        OperationalProfile([8, 5, 7, 11, 6]),
        OperationalProfile([6, 3, 5, 9, 5]),
    ]),
    data = ExtensionData[],
    modeltype = OperationalModel(
        Dict(co2 => FixedProfile(100)),
        Dict(co2 => FixedProfile(0)),
        co2,
    ),
)
    # Define the different resources
    𝒫 = [power, co2]

    # Create the nodes
    𝒩 = [
        CO2Source(
            "CO₂ source",
            cap,
            FixedProfile(2),
            FixedProfile(10),
            Dict(co2 => 1, power => 0.5),
            data,
        ),
        RefSink(
            "CO₂ demand",
            StrategicProfile([
                OperationalProfile([6, 8, 10, 6, 8]),
                OperationalProfile([4, 7, 9, 8, 6]),
            ]),
            Dict(:surplus => FixedProfile(4), :deficit => FixedProfile(10)),
            Dict(co2 => 1),
        ),
        RefSink(
            "power demand",
            StrategicProfile([
                OperationalProfile([2, 3, 4, 5, 3]),
                OperationalProfile([3, 2, 5, 3, 4]),
            ]),
            Dict(:surplus => FixedProfile(4), :deficit => FixedProfile(20)),
            Dict(power => 1),
        ),
    ]

    # Connect the nodes
    ℒ = [
        Direct("source-CO₂ demand", 𝒩[1], 𝒩[2]),
        Direct("source-power demand", 𝒩[1], 𝒩[3]),
    ]

    # Input data structure
    case = Case(𝒯, 𝒫, [𝒩, ℒ])

    return case, modeltype
end

function co2_src_model(; kwargs...)
    case, modeltype = co2_src_case(; kwargs...)
    m = create_model(case, modeltype)
    return m, case, modeltype
end

# Test that the fields of a `CO2Source` are correctly checked
# - EMB.check_node(n::CO2Source, 𝒯::TimeStructure, modeltype::EnergyModel, check_timeprofiles::Bool)
@testset "Check functions" begin
    # Set the global to true to suppress the error message
    EMB.TEST_ENV = true

    # Test that the default checks are called through a negative capacity
    @test_throws AssertionError co2_src_model(; cap = StrategicProfile([10, -10]))

    # Test that a `CaptureData` in the field `data` is not allowed
    data = ExtensionData[CaptureEnergyEmissions(0.9)]
    @test_throws AssertionError co2_src_model(; data)

    # Set the global to false to allow for error messages again
    EMB.TEST_ENV = false
end

# Test that the utility functions of a `CO2Source` return the correct values
@testset "Utility functions" begin
    # Create the node and a time structure for the indexed extraction functions
    𝒯 = TwoLevel(2, 1, SimpleTimes(5, 1))
    source = CO2Source(
        "CO₂ source",
        FixedProfile(8),
        FixedProfile(2),
        FixedProfile(10),
        Dict(co2 => 2),
        ExtensionData[],
    )

    @testset "Identification functions" begin
        # Functions of EnergyModelsBase
        @test !has_input(source)
        @test has_output(source)
        @test has_capacity(source)
        @test has_opex(source)
        @test !has_emissions(source)
    end

    @testset "Extraction functions" begin
        # Functions of EnergyModelsBase
        @test capacity(source) == FixedProfile(8)
        @test all(capacity(source, t) == 8 for t ∈ 𝒯)
        @test opex_var(source) == FixedProfile(2)
        @test all(opex_var(source, t) == 2 for t ∈ 𝒯)
        @test opex_fixed(source) == FixedProfile(10)
        @test all(opex_fixed(source, t_inv) == 10 for t_inv ∈ strategic_periods(𝒯))
        @test inputs(source) == Resource[]
        @test isnothing(inputs(source, co2))
        @test outputs(source) == [co2]
        @test outputs(source, co2) == 2
        @test node_data(source) == ExtensionData[]
    end
end

# Test that all constructors of a `CO2Source` result in the same node
@testset "Constructor methods" begin
    args = ("CO₂ source", FixedProfile(8), FixedProfile(2), FixedProfile(10), Dict(co2 => 1))
    fnames = fieldnames(CO2Source)

    # Create the reference node through the inner constructor and test the constructor
    # without the field `data`
    n_ref = CO2Source(args..., ExtensionData[])
    n_def = CO2Source(args...)
    @test all(getproperty(n_def, field) == getproperty(n_ref, field) for field ∈ fnames)
end

# Test that the constraints of a `CO2Source` are correctly implemented
@testset "Constraint implementation" begin
    function co2_src_standard_test(m, case)
        # Extract the individual elements
        n = get_nodes(case)[1]
        𝒯 = get_time_struct(case)

        # Test that the outlet flow of every output, including CO₂, is the capacity usage
        # multiplied with the conversion value
        # - EMB.constraints_flow_out(m, n::CO2Source, 𝒯::TimeStructure, modeltype::EnergyModel)
        @test all(
            value(m[:flow_out][n, t, p]) ≈ value(m[:cap_use][n, t]) * outputs(n, p)
        for t ∈ 𝒯, p ∈ outputs(n))
    end

    # Create, optimize, and test the model through the standard tests
    co2_src_optimize =
        (; kwargs...) -> element_optimize(co2_src_model, co2_src_standard_test; kwargs...)

    @testset "Base case" begin
        # Create and optimize the model
        m, case, modeltype = co2_src_optimize()
        n = get_nodes(case)[1]
        𝒯 = get_time_struct(case)

        # Test that the node supplies the CO₂ and the power outlet
        # Sp1: periods 2, 3 and 5 limited by the capacity, period 1 by the CO₂ demand,
        #      period 4 by twice the power demand (CO₂ surplus)
        # Sp2: periods 2, 3 and 5 limited by the capacity, period 1 by capacity and power
        #      demand, period 4 by the CO₂ demand (power surplus)
        # - EMB.constraints_flow_out(m, n::CO2Source, 𝒯::TimeStructure, modeltype::EnergyModel)
        exp_val = StrategicProfile([
            OperationalProfile([6, 5, 7, 10, 6]),
            OperationalProfile([6, 3, 5, 8, 5]),
        ])
        exp_fac = Dict(co2 => 1, power => 0.5)
        @test all(
            isapprox(value(m[:flow_out][n, t, p]), exp_fac[p] * exp_val[t]; atol = TEST_ATOL)
        for t ∈ 𝒯, p ∈ [co2, power])

        # Test the objective, which is the negated sum of the OPEX of both strategic periods
        # Sp1: variable OPEX of the source 2 * 57 = 114, fixed OPEX 10 * 8 = 80, penalties
        #      of the CO₂ demand 4 * 8 + 10 * 13 = 162 and of the power demand
        #      4 * 1 + 20 * 1.5 = 34, i.e., 390
        # Sp2: variable OPEX of the source 2 * 45 = 90, fixed OPEX 10 * 6 = 60, penalties
        #      of the CO₂ demand 4 * 2 + 10 * 14 = 148 and of the power demand
        #      4 * 2 + 20 * 8.5 = 178, i.e., 476
        @test objective_value(m) ≈ -(390 + 476)
    end
end

# Test that a `CO2Source` can be read from and written to input files
@testset "Input processing" begin
    @testset "Reading" begin
        # Create the case data
        case, modeltype = co2_src_case(; cap = FixedProfile(8))
        case_data = EMInp.CaseData(get_time_struct(case), get_products(case), modeltype)

        # Test that the node is created without a warning through the method for a `Source`
        # - EMInp.create_single_node(node_type::Type{<:Source}, id, node_data::Dict, case_data::AbstractCaseData, storyline::AbstractStoryline, modeltype::EnergyModel)
        # - EMInp._warn_type(::Type{CO2Source}, ::Type{RefSource}, ::Any)
        node_data = Dict(
            "type" => "CO2Source",
            "capacity" => 8,
            "OPEX_variable" => 2,
            "OPEX_fixed" => 10,
            "output" => Dict("CO₂" => 1, "Power" => 0.5),
        )
        args = ("CO₂ source", node_data, case_data, BaseStoryline(), modeltype)
        n = @test_logs EMInp.create_single_node(EMInp.NODE_MAP["CO2Source"], args...)
        n_ref = get_nodes(case)[1]
        fnames = fieldnames(CO2Source)
        @test typeof(n) == typeof(n_ref)
        @test all(getproperty(n, field) == getproperty(n_ref, field) for field ∈ fnames)
    end

    @testset "Writing" begin
        # Write the input files of the case and read them again
        case, modeltype = co2_src_case()
        𝒯 = get_time_struct(case)
        dir = mktempdir()
        casename = "case_src"
        create_input_files(case, modeltype, dir; casename, profile_threshold = 3)
        case_inp, _ = setup_case(dir, OperationalModel, 𝒯, BaseCase(casename))
        n = only(filter(n -> isa(n, CO2Source), get_nodes(case_inp)))
        n_ref = get_nodes(case)[1]

        # Test that the node is read with the values of the case
        @test all(capacity(n, t) == capacity(n_ref, t) for t ∈ 𝒯)
        @test opex_var(n) == opex_var(n_ref)
        @test opex_fixed(n) == opex_fixed(n_ref)
        @test issetequal(outputs(n), outputs(n_ref))
        @test all(outputs(n, p) == outputs(n_ref, p) for p ∈ outputs(n_ref))
        @test isempty(node_data(n))
    end
end

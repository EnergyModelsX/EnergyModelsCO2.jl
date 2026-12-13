# Declare all resources of the case
ng = ResourceCarrier("NG", 0.2)
power = ResourceCarrier("Power", 0.0)
heat = ResourceCarrier("Heat", 0.0)
proxy = ResourceCarrier("CO₂ proxy", 0.0)
co2 = ResourceEmit("CO₂", 1.0)
ch4 = ResourceEmit("CH₄", 25.0)

# Declare a test type of `NetworkNodeWithRetrofit` with the field `co2_proxy`
struct TestRetrofit <: NetworkNodeWithRetrofit
    id::Any
    cap::TimeProfile
    opex_var::TimeProfile
    opex_fixed::TimeProfile
    input::Dict{<:Resource,<:Real}
    output::Dict{<:Resource,<:Real}
    co2_proxy::Resource
    data::Array{<:ExtensionData}
end

# Declare a test type of `NetworkNodeWithRetrofit` without the field `co2_proxy`, but with
# a method for `EMC.co2_proxy`
struct TestRetrofitMethod <: NetworkNodeWithRetrofit
    id::Any
    cap::TimeProfile
    opex_var::TimeProfile
    opex_fixed::TimeProfile
    input::Dict{<:Resource,<:Real}
    output::Dict{<:Resource,<:Real}
    data::Array{<:ExtensionData}
end
EMC.co2_proxy(::TestRetrofitMethod) = proxy

# Declare the tested types of `NetworkNodeWithRetrofit`
retrofit_types = [RefNetworkNodeRetrofit, TestRetrofit]

"""
    retrofit_case(; kwargs...)

Create the `Case` and `modeltype` for the tests of the `NetworkNodeWithRetrofit` nodes and
of `CCSRetroFit`. A natural gas source supplies the retrofit node, which produces power
for the demand of the sink and, as by-product, 0.5 units of heat per unit of power for a
heat sink that accepts any amount. The node consumes 2 units of natural gas per unit of
power. Its CO₂ is passed as proxy to the `CCSRetroFit` node, which consumes 0.05 units of
natural gas per unit of flue gas and sends the captured CO₂ to a `CO2Storage`. The
emission price of 30 exceeds all other costs of capturing, including the variable OPEX of
0.5 per unit of flue gas and the fixed OPEX of 1 per unit of capacity of the capture unit,
so that it captures as much as its capacity and the upper bound of its capture allow.

The demand varies between the operational periods. The capacity of the capture unit (3)
is below the proxy flow in the periods of high demand and above it in the other periods,
so that both the capacity and the upper bound of the captured CO₂ are binding in each
strategic period. The default capture data are `CaptureEnergyEmissions` for the retrofit
node and `CaptureFlueGas` for the capture unit, both with process emissions of CH₄ as a
second `ResourceEmit`.
"""
function retrofit_case(;
    retrofit_type = RefNetworkNodeRetrofit,
    𝒯 = TwoLevel(2, 1, SimpleTimes([1, 1, 2, 2, 2]); op_per_strat = 8.0),
    process_cap = FixedProfile(10),
    process_data = ExtensionData[
        CaptureEnergyEmissions(Dict{ResourceEmit,Float64}(ch4 => 0.05), 0.9),
    ],
    ccs_cap = FixedProfile(3),
    ccs_output = Dict(co2 => 0),
    ccs_data = ExtensionData[
        EMC.CaptureFlueGas(Dict{ResourceEmit,Float64}(ch4 => 0.02), 0.9),
    ],
    modeltype = OperationalModel(
        Dict(co2 => FixedProfile(60), ch4 => FixedProfile(60)),
        Dict(co2 => FixedProfile(30), ch4 => FixedProfile(10)),
        co2,
    ),
)
    # Declare the resources and the demand of the case
    𝒫 = [ng, power, heat, proxy, co2, ch4]
    demand = StrategicProfile([
        OperationalProfile([10, 5, 10, 8, 4]),
        OperationalProfile([6, 9, 3, 9, 6]),
    ])

    # Create the nodes
    𝒩 = [
        RefSource("ng", FixedProfile(25), FixedProfile(3), FixedProfile(1), Dict(ng => 1)),
        retrofit_type(
            "process",
            process_cap,
            FixedProfile(5.5),
            FixedProfile(0),
            Dict(ng => 2),
            Dict(power => 1, heat => 0.5),
            proxy,
            process_data,
        ),
        CCSRetroFit(
            "ccs",
            ccs_cap,
            FixedProfile(0.5),
            FixedProfile(1),
            Dict(ng => 0.05),
            ccs_output,
            proxy,
            ccs_data,
        ),
        RefSink(
            "demand",
            demand,
            Dict(:surplus => FixedProfile(0), :deficit => FixedProfile(1e6)),
            Dict(power => 1),
        ),
        CO2Storage(
            "co2",
            StorCapOpex(FixedProfile(10), FixedProfile(-2), FixedProfile(1)),
            StorCap(FixedProfile(100)),
            co2,
            Dict(co2 => 1),
        ),
        RefSink(
            "heat",
            FixedProfile(0),
            Dict(:surplus => FixedProfile(0), :deficit => FixedProfile(1e6)),
            Dict(heat => 1),
        ),
    ]

    # Connect the nodes
    ℒ = [
        Direct("ng-process", 𝒩[1], 𝒩[2]),
        Direct("ng-ccs", 𝒩[1], 𝒩[3]),
        Direct("process-demand", 𝒩[2], 𝒩[4]),
        Direct("process-ccs", 𝒩[2], 𝒩[3]),
        Direct("ccs-co2", 𝒩[3], 𝒩[5]),
        Direct("process-heat", 𝒩[2], 𝒩[6]),
    ]

    return Case(𝒯, 𝒫, [𝒩, ℒ]), modeltype
end

function retrofit_model(; kwargs...)
    case, modeltype = retrofit_case(; kwargs...)
    m = create_model(case, modeltype)
    return m, case, modeltype
end

# Test that the fields of the `NetworkNodeWithRetrofit` nodes and of `CCSRetroFit` are
# correctly checked
@testset "Check functions" begin
    # Set the global to true to suppress the error message
    EMB.TEST_ENV = true

    # Test the method for a `NetworkNodeWithRetrofit`
    # - EMB.check_node(n::NetworkNodeWithRetrofit, 𝒯::TimeStructure, modeltype::EnergyModel, check_timeprofiles::Bool)
    @testset "NetworkNodeWithRetrofit" begin
        # Test that the default checks are called through a negative capacity
        @test_throws AssertionError retrofit_model(; process_cap = FixedProfile(-10))

        # Test that a retrofit node requires `CaptureData`
        @test_throws AssertionError retrofit_model(; process_data = ExtensionData[])

        # Test that `CaptureFlueGas` is not allowed for a retrofit node
        process_data = ExtensionData[EMC.CaptureFlueGas(0.9)]
        @test_throws AssertionError retrofit_model(; process_data)
    end

    # Test the method for a `CCSRetroFit`
    # - EMB.check_node(n::CCSRetroFit, 𝒯::TimeStructure, modeltype::EnergyModel, check_timeprofiles::Bool)
    @testset "CCSRetroFit" begin
        # Test that the default checks are called through a negative capacity
        @test_throws AssertionError retrofit_model(; ccs_cap = FixedProfile(-5))

        # Test that a `CCSRetroFit` requires `CaptureData`
        @test_throws AssertionError retrofit_model(; ccs_data = ExtensionData[])

        # Test that the output of a `CCSRetroFit` must include CO₂
        @test_throws AssertionError retrofit_model(; ccs_output = Dict(ch4 => 0))
    end

    # Set the global to false to allow for error messages again
    EMB.TEST_ENV = false
end

# Test that the utility functions of the `NetworkNodeWithRetrofit` nodes, of `CCSRetroFit`
# and of `CaptureFlueGas` return the correct values
@testset "Utility functions" begin
    # Create the nodes and a time structure for the indexed extraction functions
    𝒯 = TwoLevel(2, 1, SimpleTimes(5, 1))
    𝒯ᴵⁿᵛ = strategic_periods(𝒯)
    process_data = ExtensionData[CaptureEnergyEmissions(Dict(co2 => 0.1), 0.9)]
    ccs_data = ExtensionData[EMC.CaptureFlueGas(0.9)]
    retrofit_nodes = [
        retrofit_type(
            "process",
            FixedProfile(10),
            FixedProfile(5.5),
            FixedProfile(2),
            Dict(ng => 2),
            Dict(power => 1),
            proxy,
            process_data,
        ) for retrofit_type ∈ retrofit_types
    ]
    ccs = CCSRetroFit(
        "ccs",
        FixedProfile(5),
        FixedProfile(0.5),
        FixedProfile(1),
        Dict(ng => 0.05),
        Dict(co2 => 0),
        proxy,
        ccs_data,
    )
    nodes = [retrofit_nodes; ccs]

    @testset "Identification functions" begin
        # Functions of EnergyModelsBase
        @test all(has_input(n) for n ∈ nodes)
        @test all(has_output(n) for n ∈ nodes)
        @test all(has_capacity(n) for n ∈ nodes)
        @test all(has_opex(n) for n ∈ nodes)
        @test all(has_emissions(n) for n ∈ nodes)

        nodes_empty = [
            retrofit_type(
                "process",
                FixedProfile(10),
                FixedProfile(5.5),
                FixedProfile(2),
                Dict(ng => 2),
                Dict(power => 1),
                proxy,
                ExtensionData[],
            ) for retrofit_type ∈ retrofit_types
        ]
        @test all(!has_emissions(n) for n ∈ nodes_empty)
    end

    @testset "Extraction functions" begin
        @testset "RefNetworkNodeRetrofit" begin
            n = retrofit_nodes[1]

            # Functions of EnergyModelsBase
            @test capacity(n) == FixedProfile(10)
            @test all(capacity(n, t) == 10 for t ∈ 𝒯)
            @test opex_var(n) == FixedProfile(5.5)
            @test all(opex_var(n, t) == 5.5 for t ∈ 𝒯)
            @test opex_fixed(n) == FixedProfile(2)
            @test all(opex_fixed(n, t_inv) == 2 for t_inv ∈ 𝒯ᴵⁿᵛ)
            @test issetequal(inputs(n), [ng])
            @test inputs(n, ng) == 2
            @test node_data(n) == process_data

            # New methods of EnergyModelsCO2 for functions of EnergyModelsBase
            @test issetequal(outputs(n), [proxy, power])
            @test outputs(n, power) == 1
            @test outputs(n, proxy) == 0
            @test_throws KeyError outputs(n, ng)
            n_proxy = RefNetworkNodeRetrofit(
                "process",
                FixedProfile(10),
                FixedProfile(5.5),
                FixedProfile(2),
                Dict(ng => 2),
                Dict(power => 1, proxy => 0),
                proxy,
                process_data,
            )
            @test length(outputs(n_proxy)) == 2
            @test issetequal(outputs(n_proxy), [proxy, power])
            @test outputs(n_proxy, proxy) == 0

            # New functions of EnergyModelsCO2
            @test EMC.co2_proxy(n) == proxy
        end

        @testset "CCSRetroFit" begin
            # Functions of EnergyModelsBase
            @test capacity(ccs) == FixedProfile(5)
            @test all(capacity(ccs, t) == 5 for t ∈ 𝒯)
            @test opex_var(ccs) == FixedProfile(0.5)
            @test all(opex_var(ccs, t) == 0.5 for t ∈ 𝒯)
            @test opex_fixed(ccs) == FixedProfile(1)
            @test all(opex_fixed(ccs, t_inv) == 1 for t_inv ∈ 𝒯ᴵⁿᵛ)
            @test issetequal(outputs(ccs), [co2])
            @test outputs(ccs, co2) == 0
            @test node_data(ccs) == ccs_data

            # New methods of EnergyModelsCO2 for functions of EnergyModelsBase
            @test issetequal(inputs(ccs), [proxy, ng])
            @test inputs(ccs, ng) == 0.05
            @test inputs(ccs, proxy) == 0
            @test_throws KeyError inputs(ccs, power)
            ccs_proxy = CCSRetroFit(
                "ccs",
                FixedProfile(5),
                FixedProfile(0.5),
                FixedProfile(1),
                Dict(ng => 0.05, proxy => 0),
                Dict(co2 => 0),
                proxy,
                ccs_data,
            )
            @test length(inputs(ccs_proxy)) == 2
            @test issetequal(inputs(ccs_proxy), [proxy, ng])
            @test inputs(ccs_proxy, proxy) == 0

            # New functions of EnergyModelsCO2
            @test EMC.co2_proxy(ccs) == proxy
        end

        # New functions of EnergyModelsCO2 for nodes without the field `co2_proxy`
        source = RefSource(
            "source",
            FixedProfile(10),
            FixedProfile(1),
            FixedProfile(0),
            Dict(ng => 1),
        )
        @test_throws ErrorException EMC.co2_proxy(source)
        n_method = TestRetrofitMethod(
            "process",
            FixedProfile(10),
            FixedProfile(5.5),
            FixedProfile(2),
            Dict(ng => 2),
            Dict(power => 1),
            process_data,
        )

        @test issetequal(outputs(n_method), [proxy, power])
        @test outputs(n_method, proxy) == 0
        @test outputs(n_method, power) == 1

        @testset "CaptureFlueGas" begin
            # Functions of EnergyModelsBase
            data = EMC.CaptureFlueGas(0.9)
            @test co2_capture(data) == 0.9
            @test isempty(process_emissions(data))
            @test process_emissions(data, co2) == FixedProfile(0)
            @test all(process_emissions(data, co2, t) == 0 for t ∈ 𝒯)
            data = EMC.CaptureFlueGas(Dict{ResourceEmit,Float64}(co2 => 0.1), 0.8)
            @test co2_capture(data) == 0.8
            @test process_emissions(data) == [co2]
            @test process_emissions(data, co2) == FixedProfile(0.1)
            @test process_emissions(data, ch4) == FixedProfile(0)
            @test all(process_emissions(data, co2, t) == 0.1 for t ∈ 𝒯)
            @test all(process_emissions(data, ch4, t) == 0 for t ∈ 𝒯)
            emissions = Dict{ResourceEmit,FixedProfile{Float64}}(co2 => FixedProfile(0.1))
            data = EMC.CaptureFlueGas(emissions, 0.8)
            @test process_emissions(data, co2) == FixedProfile(0.1)
            @test process_emissions(data, ch4) == FixedProfile(0)
            @test all(process_emissions(data, co2, t) == 0.1 for t ∈ 𝒯)
            @test all(process_emissions(data, ch4, t) == 0 for t ∈ 𝒯)
        end
    end
end

# Test that all constructors of the `NetworkNodeWithRetrofit` nodes and of `CaptureFlueGas`
# result in the same objects
@testset "Constructor methods" begin
    @testset "NetworkCCSRetrofit" begin
        # Test that the legacy constructor returns a `RefNetworkNodeRetrofit` and warns
        args = (
            "process",
            FixedProfile(10),
            FixedProfile(5.5),
            FixedProfile(0),
            Dict(ng => 2),
            Dict(power => 1),
            proxy,
            ExtensionData[CaptureEnergyEmissions(0.9)],
        )
        fnames = fieldnames(RefNetworkNodeRetrofit)
        n_ref = RefNetworkNodeRetrofit(args...)
        n_leg = @test_logs (:warn, r"`NetworkCCSRetrofit`") NetworkCCSRetrofit(args...)
        @test typeof(n_leg) == typeof(n_ref)
        @test all(getproperty(n_leg, f) == getproperty(n_ref, f) for f ∈ fnames)
    end

    @testset "CaptureFlueGas" begin
        # Create the reference objects through the inner constructor
        fnames = fieldnames(EMC.CaptureFlueGas)
        data_ref = EMC.CaptureFlueGas(Dict{ResourceEmit,Float64}(), 0.9)
        emissions = Dict{ResourceEmit,Float64}(co2 => 0.1)
        data_emi_ref = EMC.CaptureFlueGas(emissions, 0.9)

        # Test the constructor without emissions
        data_def = EMC.CaptureFlueGas(0.9)
        @test typeof(data_def) == typeof(data_ref)
        @test all(getproperty(data_def, f) == getproperty(data_ref, f) for f ∈ fnames)

        # Test the legacy constructors
        data_leg = @test_logs (:warn, r"`CaptureNone`") CaptureNone(0.9)
        @test typeof(data_leg) == typeof(data_ref)
        @test all(getproperty(data_leg, f) == getproperty(data_ref, f) for f ∈ fnames)
        data_leg = @test_logs (:warn, r"`CaptureNone`") CaptureNone(emissions, 0.9)
        @test typeof(data_leg) == typeof(data_emi_ref)
        @test all(getproperty(data_leg, f) == getproperty(data_emi_ref, f) for f ∈ fnames)

        # Test the constructors with a dictionary of the type `Dict{ResourceEmit{Float64},Float64}`
        @test isa(EMC.CaptureFlueGas(Dict(co2 => 0.1), 0.9), EMC.CaptureFlueGas{Float64})
        data_leg = @test_logs (:warn, r"`CaptureNone`") CaptureNone(Dict(co2 => 0.1), 0.9)
        @test isa(data_leg, EMC.CaptureFlueGas{Float64})
    end
end

# Test that the constraints of the `NetworkNodeWithRetrofit` nodes and of `CCSRetroFit` are
# correctly implemented
@testset "Constraint implementation" begin
    function retrofit_standard_test(m, case)
        # Extract the individual elements
        process, ccs = get_nodes(case)[[2, 3]]
        𝒯 = get_time_struct(case)
        𝒫ᵉᵐ = [p for p ∈ get_products(case) if isa(p, ResourceEmit) && p ≠ co2]
        𝒫ⁱⁿ_ccs = setdiff(inputs(ccs), [EMC.co2_proxy(ccs)])
        data_proc = first(node_data(process))
        data_ccs = first(node_data(ccs))

        # Reassign the values of the variables
        var_in_proc = value.(m[:flow_in][process, :, :])
        var_out_proc = value.(m[:flow_out][process, :, :])
        var_use_proc = value.(m[:cap_use][process, :])
        var_emit_proc = value.(m[:emissions_node][process, :, :])
        var_in_ccs = value.(m[:flow_in][ccs, :, :])
        var_out_ccs = value.(m[:flow_out][ccs, :, :])
        var_use_ccs = value.(m[:cap_use][ccs, :])
        var_emit_ccs = value.(m[:emissions_node][ccs, :, :])

        # Declare the emission terms of the capture types: energy related (`en`) and
        # process emissions (`pr`), and the share of both that the type captures (`tot`)
        capt_en(data) =
            isa(data, Union{CaptureEnergyEmissions,CaptureProcessEnergyEmissions})
        capt_pr(data) =
            isa(data, Union{CaptureProcessEmissions,CaptureProcessEnergyEmissions})
        en_proc(t) = sum(co2_int(p) * var_in_proc[t, p] for p ∈ inputs(process))
        pr_proc(t) = var_use_proc[t] * process_emissions(data_proc, co2, t)
        tot_proc(t) = capt_en(data_proc) * en_proc(t) + capt_pr(data_proc) * pr_proc(t)
        en_ccs(t) = sum(co2_int(p) * var_in_ccs[t, p] for p ∈ 𝒫ⁱⁿ_ccs)
        pr_ccs(t) = var_use_ccs[t] * process_emissions(data_ccs, co2, t)
        tot_ccs(t) =
            var_use_ccs[t] + capt_en(data_ccs) * en_ccs(t) + capt_pr(data_ccs) * pr_ccs(t)

        # Test that the proxy is an output of the retrofit node and an input of the
        # capture unit, and neither an input of the former nor an output of the latter
        # - EMB.outputs(n::NetworkNodeWithRetrofit)
        # - EMB.inputs(n::CCSRetroFit)
        @test all(haskey(m[:flow_out], (process, t, proxy)) for t ∈ 𝒯)
        @test all(!haskey(m[:flow_in], (process, t, proxy)) for t ∈ 𝒯)
        @test all(haskey(m[:flow_in], (ccs, t, proxy)) for t ∈ 𝒯)
        @test all(!haskey(m[:flow_out], (ccs, t, proxy)) for t ∈ 𝒯)

        # Test that the outflows of the retrofit node follow the capacity usage for all
        # outputs but the proxy
        # - EMB.constraints_flow_out(m, n::NetworkNodeWithRetrofit, 𝒯::TimeStructure, modeltype::EnergyModel)
        @test all(
            var_out_proc[t, p] ≈ outputs(process, p) * var_use_proc[t]
        for t ∈ 𝒯, p ∈ setdiff(outputs(process), [EMC.co2_proxy(process)]))

        # Test that the CO₂ of the retrofit node is either emitted or, for the share that
        # the capture type captures, sent to the proxy
        # - EMB.constraints_ext_data(m, n::NetworkNodeWithRetrofit, 𝒯::TimeStructure, 𝒫, modeltype::EnergyModel, data::CaptureEnergyEmissions)
        # - EMB.constraints_ext_data(m, n::NetworkNodeWithRetrofit, 𝒯::TimeStructure, 𝒫, modeltype::EnergyModel, data::CaptureProcessEmissions)
        # - EMB.constraints_ext_data(m, n::NetworkNodeWithRetrofit, 𝒯::TimeStructure, 𝒫, modeltype::EnergyModel, data::CaptureProcessEnergyEmissions)
        @test all(
            isapprox(
                var_emit_proc[t, co2],
                en_proc(t) + pr_proc(t) - co2_capture(data_proc) * tot_proc(t);
                atol = TEST_ATOL,
            )
        for t ∈ 𝒯)
        @test all(
            isapprox(
                var_out_proc[t, EMC.co2_proxy(process)],
                co2_capture(data_proc) * tot_proc(t);
                atol = TEST_ATOL,
            )
        for t ∈ 𝒯)

        # Test that the other emissions of the retrofit node are the process emissions
        # - EMB.constraints_ext_data(m, n::NetworkNodeWithRetrofit, 𝒯::TimeStructure, 𝒫, modeltype::EnergyModel, data::CaptureEnergyEmissions)
        # - EMB.constraints_ext_data(m, n::NetworkNodeWithRetrofit, 𝒯::TimeStructure, 𝒫, modeltype::EnergyModel, data::CaptureProcessEmissions)
        # - EMB.constraints_ext_data(m, n::NetworkNodeWithRetrofit, 𝒯::TimeStructure, 𝒫, modeltype::EnergyModel, data::CaptureProcessEnergyEmissions)
        @test all(
            isapprox(
                var_emit_proc[t, p],
                var_use_proc[t] * process_emissions(data_proc, p, t);
                atol = TEST_ATOL,
            )
        for t ∈ 𝒯, p ∈ 𝒫ᵉᵐ)

        # Test that the inflows of the capture unit follow the capacity usage for all
        # inputs but the proxy
        # - EMB.create_node(m, n::CCSRetroFit, 𝒯::TimeStructure, 𝒫, modeltype::EnergyModel)
        @test all(
            var_in_ccs[t, p] ≈ inputs(ccs, p) * var_use_ccs[t]
        for t ∈ 𝒯, p ∈ 𝒫ⁱⁿ_ccs)

        # Test that the capacity usage of the capture unit is limited by its capacity
        # - EMB.create_node(m, n::CCSRetroFit, 𝒯::TimeStructure, 𝒫, modeltype::EnergyModel)
        @test all(var_use_ccs[t] ≲ value(m[:cap_inst][ccs, t]) for t ∈ 𝒯)

        # Test that the CO₂ leaving the capture unit is the capture rate of the total that
        # the capture type captures
        # - EMB.constraints_ext_data(m, n::CCSRetroFit, 𝒯::TimeStructure, 𝒫, modeltype::EnergyModel, data::CaptureFlueGas)
        # - EMB.constraints_ext_data(m, n::CCSRetroFit, 𝒯::TimeStructure, 𝒫, modeltype::EnergyModel, data::CaptureEnergyEmissions)
        # - EMB.constraints_ext_data(m, n::CCSRetroFit, 𝒯::TimeStructure, 𝒫, modeltype::EnergyModel, data::CaptureProcessEmissions)
        # - EMB.constraints_ext_data(m, n::CCSRetroFit, 𝒯::TimeStructure, 𝒫, modeltype::EnergyModel, data::CaptureProcessEnergyEmissions)
        @test all(
            isapprox(
                var_out_ccs[t, co2],
                co2_capture(data_ccs) * tot_ccs(t);
                atol = TEST_ATOL,
            )
        for t ∈ 𝒯)

        # Test that the CO₂ leaving the capture unit stays below the capture rate of the
        # CO₂ that enters it, which limits the capture if the unit is oversized
        # - EMB.constraints_ext_data(m, n::CCSRetroFit, 𝒯::TimeStructure, 𝒫, modeltype::EnergyModel, data::CaptureFlueGas)
        # - EMB.constraints_ext_data(m, n::CCSRetroFit, 𝒯::TimeStructure, 𝒫, modeltype::EnergyModel, data::CaptureEnergyEmissions)
        # - EMB.constraints_ext_data(m, n::CCSRetroFit, 𝒯::TimeStructure, 𝒫, modeltype::EnergyModel, data::CaptureProcessEmissions)
        # - EMB.constraints_ext_data(m, n::CCSRetroFit, 𝒯::TimeStructure, 𝒫, modeltype::EnergyModel, data::CaptureProcessEnergyEmissions)
        @test all(
            var_out_ccs[t, co2] ≲
                co2_capture(data_ccs) * (
                    var_in_ccs[t, EMC.co2_proxy(ccs)] +
                    capt_en(data_ccs) * en_ccs(t) +
                    capt_pr(data_ccs) * pr_ccs(t)
                )
        for t ∈ 𝒯)

        # Test that the emissions of CO₂ of the capture unit are the proxy flow, its
        # process emissions, and its energy related emissions minus the captured CO₂
        # - EMB.constraints_ext_data(m, n::CCSRetroFit, 𝒯::TimeStructure, 𝒫, modeltype::EnergyModel, data::CaptureFlueGas)
        # - EMB.constraints_ext_data(m, n::CCSRetroFit, 𝒯::TimeStructure, 𝒫, modeltype::EnergyModel, data::CaptureEnergyEmissions)
        # - EMB.constraints_ext_data(m, n::CCSRetroFit, 𝒯::TimeStructure, 𝒫, modeltype::EnergyModel, data::CaptureProcessEmissions)
        # - EMB.constraints_ext_data(m, n::CCSRetroFit, 𝒯::TimeStructure, 𝒫, modeltype::EnergyModel, data::CaptureProcessEnergyEmissions)
        @test all(
            isapprox(
                var_emit_ccs[t, co2],
                var_in_ccs[t, EMC.co2_proxy(ccs)] + pr_ccs(t) + en_ccs(t) -
                var_out_ccs[t, co2];
                atol = TEST_ATOL,
            )
        for t ∈ 𝒯)

        # Test that the other emissions of the capture unit are the process emissions
        # - EMB.constraints_ext_data(m, n::CCSRetroFit, 𝒯::TimeStructure, 𝒫, modeltype::EnergyModel, data::CaptureFlueGas)
        # - EMB.constraints_ext_data(m, n::CCSRetroFit, 𝒯::TimeStructure, 𝒫, modeltype::EnergyModel, data::CaptureEnergyEmissions)
        # - EMB.constraints_ext_data(m, n::CCSRetroFit, 𝒯::TimeStructure, 𝒫, modeltype::EnergyModel, data::CaptureProcessEmissions)
        # - EMB.constraints_ext_data(m, n::CCSRetroFit, 𝒯::TimeStructure, 𝒫, modeltype::EnergyModel, data::CaptureProcessEnergyEmissions)
        @test all(
            isapprox(
                var_emit_ccs[t, p],
                var_use_ccs[t] * process_emissions(data_ccs, p, t);
                atol = TEST_ATOL,
            )
        for t ∈ 𝒯, p ∈ 𝒫ᵉᵐ)
    end

    # Create, optimize, and test the model through the standard tests
    retrofit_optimize =
        (; kwargs...) -> element_optimize(retrofit_model, retrofit_standard_test; kwargs...)

    # Create the capture data of the combinations with process emissions of CH₄ as second
    # `ResourceEmit` (0.05 per capacity usage of the retrofit node, 0.02 for the capture
    # unit), and process emissions of CO₂ if the data type requires them
    emi(pairs...) = Dict{ResourceEmit,Float64}(pairs...)

    @testset "Base case" begin
        # Create and optimize the model with the default capture data
        # `CaptureEnergyEmissions` and `CaptureFlueGas`
        m, case, modeltype = retrofit_optimize()
        process, ccs = get_nodes(case)[[2, 3]]
        𝒯 = get_time_struct(case)
        𝒯ᴵⁿᵛ = strategic_periods(𝒯)

        # Reassign the values of the variables
        var_emit_proc = value.(m[:emissions_node][process, :, :])
        var_emit_ccs = value.(m[:emissions_node][ccs, :, :])

        # Test that the proxy flow is the capture rate of the energy related emissions
        # Sp1: Demand [10, 5, 10, 8, 4] requires 2 NG per unit
        # Sp2: Demand [6, 9, 3, 9, 6] requires 2 NG per unit
        # - EMB.constraints_ext_data(m, n::NetworkNodeWithRetrofit, 𝒯::TimeStructure, 𝒫, modeltype::EnergyModel, data::CaptureEnergyEmissions)
        exp_val = StrategicProfile([
            OperationalProfile([3.6, 1.8, 3.6, 2.88, 1.44]),
            OperationalProfile([2.16, 3.24, 1.08, 3.24, 2.16]),
        ])
        @test all(
            isapprox(
                value(m[:flow_out][process, t, proxy]),
                exp_val[t];
                atol = TEST_ATOL,
            )
        for t ∈ 𝒯)

        # Test that the emissions of the retrofit node are the uncaptured share
        # Sp1: Uncaptured share of the energy related CO₂ follows the demand
        # Sp2: Uncaptured share of the energy related CO₂ follows the demand
        # - EMB.constraints_ext_data(m, n::NetworkNodeWithRetrofit, 𝒯::TimeStructure, 𝒫, modeltype::EnergyModel, data::CaptureEnergyEmissions)
        exp_val = StrategicProfile([
            OperationalProfile([0.4, 0.2, 0.4, 0.32, 0.16]),
            OperationalProfile([0.24, 0.36, 0.12, 0.36, 0.24]),
        ])
        @test all(
            isapprox(var_emit_proc[t, co2], exp_val[t]; atol = TEST_ATOL)
        for t ∈ 𝒯)

        # Test that the process emissions of CH₄ of the retrofit node follow the demand
        # Sp1: Follow the demand
        # Sp2: Follow the demand
        # - EMB.constraints_ext_data(m, n::NetworkNodeWithRetrofit, 𝒯::TimeStructure, 𝒫, modeltype::EnergyModel, data::CaptureEnergyEmissions)
        exp_val = StrategicProfile([
            OperationalProfile([0.5, 0.25, 0.5, 0.4, 0.2]),
            OperationalProfile([0.3, 0.45, 0.15, 0.45, 0.3]),
        ])
        @test all(
            isapprox(var_emit_proc[t, ch4], exp_val[t]; atol = TEST_ATOL)
        for t ∈ 𝒯)

        # Test that the capture unit handles the proxy flow up to its capacity of 3
        # Sp1: Capacity binds in periods 1 and 3, proxy flow in the others
        # Sp2: Capacity binds in periods 2 and 4, proxy flow in the others
        # - EMB.constraints_ext_data(m, n::CCSRetroFit, 𝒯::TimeStructure, 𝒫, modeltype::EnergyModel, data::CaptureFlueGas)
        exp_use = StrategicProfile([
            OperationalProfile([3, 1.8, 3, 2.88, 1.44]),
            OperationalProfile([2.16, 3, 1.08, 3, 2.16]),
        ])
        @test all(
            isapprox(value(m[:cap_use][ccs, t]), exp_use[t]; atol = TEST_ATOL)
        for t ∈ 𝒯)

        # Test that the capture unit consumes 0.05 NG per unit of its capacity usage
        # Sp1: Follows the handled flue gas
        # Sp2: Follows the handled flue gas
        # - EMB.create_node(m, n::CCSRetroFit, 𝒯::TimeStructure, 𝒫, modeltype::EnergyModel)
        @test all(
            isapprox(value(m[:flow_in][ccs, t, ng]), 0.05 * exp_use[t]; atol = TEST_ATOL)
        for t ∈ 𝒯)

        # Test that the capture unit captures the capture rate of 0.9 of the handled flue
        # gas
        # Sp1: Follows the handled flue gas
        # Sp2: Follows the handled flue gas
        # - EMB.constraints_ext_data(m, n::CCSRetroFit, 𝒯::TimeStructure, 𝒫, modeltype::EnergyModel, data::CaptureFlueGas)
        @test all(
            isapprox(value(m[:flow_out][ccs, t, co2]), 0.9 * exp_use[t]; atol = TEST_ATOL)
        for t ∈ 𝒯)

        # Test that the emissions of the capture unit are the proxy flow that is not
        # captured plus the emissions of its own natural gas use
        # Sp1: Large share of the proxy flow remains in periods 1 and 3 (capacity)
        # Sp2: Large share of the proxy flow remains in periods 2 and 4 (capacity)
        # - EMB.constraints_ext_data(m, n::CCSRetroFit, 𝒯::TimeStructure, 𝒫, modeltype::EnergyModel, data::CaptureFlueGas)
        exp_val = StrategicProfile([
            OperationalProfile([0.93, 0.198, 0.93, 0.3168, 0.1584]),
            OperationalProfile([0.2376, 0.57, 0.1188, 0.57, 0.2376]),
        ])
        @test all(
            isapprox(var_emit_ccs[t, co2], exp_val[t]; atol = TEST_ATOL)
        for t ∈ 𝒯)

        # Test that the process emissions of CH₄ of the capture unit are 0.02 per unit of
        # its capacity usage
        # Sp1: Follow the handled flue gas
        # Sp2: Follow the handled flue gas
        # - EMB.constraints_ext_data(m, n::CCSRetroFit, 𝒯::TimeStructure, 𝒫, modeltype::EnergyModel, data::CaptureFlueGas)
        @test all(
            isapprox(var_emit_ccs[t, ch4], 0.02 * exp_use[t]; atol = TEST_ATOL)
        for t ∈ 𝒯)

        # Test that the variable OPEX are applied to the capacity usage of the capture
        # unit
        # Sp1: Capacity usage [3, 1.8, 3, 2.88, 1.44] with durations [1, 1, 2, 2, 2]
        # Sp2: Capacity usage [2.16, 3, 1.08, 3, 2.16] with durations [1, 1, 2, 2, 2]
        # - EMB.create_node(m, n::CCSRetroFit, 𝒯::TimeStructure, 𝒫, modeltype::EnergyModel)
        exp_val = StrategicProfile([9.72, 8.82])
        @test all(
            isapprox(value(m[:opex_var][ccs, t_inv]), exp_val[t_inv]; atol = TEST_ATOL)
        for t_inv ∈ 𝒯ᴵⁿᵛ)

        # Test that the fixed OPEX are applied to the installed capacity of 3
        # - EMB.create_node(m, n::CCSRetroFit, 𝒯::TimeStructure, 𝒫, modeltype::EnergyModel)
        @test all(
            isapprox(value(m[:opex_fixed][ccs, t_inv]), 3; atol = TEST_ATOL)
        for t_inv ∈ 𝒯ᴵⁿᵛ)

        # Test the objective, which is the negated sum of the costs of the periods
        # Sp1: natural gas 3 * 118.972 + 25 = 381.916, retrofit node 5.5 * 59 = 324.5,
        #      capture unit 0.5 * 19.44 + 3 = 12.72, storage -2 * 17.496 + 10 = -24.992,
        #      emissions of CO₂ 30 * 6.2984 = 188.952 and of CH₄ 10 * 3.3388 = 33.388,
        #      i.e., 916.484
        # Sp2: natural gas 3 * 102.882 + 25 = 333.646, retrofit node 5.5 * 51 = 280.5,
        #      capture unit 0.5 * 17.64 + 3 = 11.82, storage -2 * 15.876 + 10 = -21.752,
        #      emissions of CO₂ 30 * 4.7004 = 141.012 and of CH₄ 10 * 2.9028 = 29.028,
        #      i.e., 774.254
        @test objective_value(m) ≈ -(916.484 + 774.254)
    end

    @testset "Retrofit: CaptureEnergyEmissions and CCS: CaptureEnergyEmissions" begin
        m, case, modeltype = retrofit_optimize(;
            process_data = ExtensionData[
                CaptureEnergyEmissions(emi(co2 => 0.1, ch4 => 0.05), 0.9),
            ],
            ccs_data = ExtensionData[
                CaptureEnergyEmissions(emi(co2 => 0.1, ch4 => 0.02), 0.9),
            ],
        )
        process, ccs = get_nodes(case)[[2, 3]]
        𝒯 = get_time_struct(case)

        # Test that the emissions of the retrofit node are the uncaptured energy related
        # emissions plus the process emissions, which are not captured
        # Sp1: Follows the demand
        # Sp2: Follows the demand
        # - EMB.constraints_ext_data(m, n::NetworkNodeWithRetrofit, 𝒯::TimeStructure, 𝒫, modeltype::EnergyModel, data::CaptureEnergyEmissions)
        exp_val = StrategicProfile([
            OperationalProfile([1.4, 0.7, 1.4, 1.12, 0.56]),
            OperationalProfile([0.84, 1.26, 0.42, 1.26, 0.84]),
        ])
        @test all(
            isapprox(
                value(m[:emissions_node][process, t, co2]),
                exp_val[t];
                atol = TEST_ATOL,
            )
        for t ∈ 𝒯)

        # Test that the capture unit captures the capture rate of the handled flue gas
        # and of the CO₂ of its own natural gas use
        # Sp1: Follows the handled flue gas
        # Sp2: Follows the handled flue gas
        # - EMB.constraints_ext_data(m, n::CCSRetroFit, 𝒯::TimeStructure, 𝒫, modeltype::EnergyModel, data::CaptureEnergyEmissions)
        exp_val = StrategicProfile([
            OperationalProfile([2.727, 1.6362, 2.727, 2.61792, 1.30896]),
            OperationalProfile([1.96344, 2.727, 0.98172, 2.727, 1.96344]),
        ])
        @test all(
            isapprox(value(m[:flow_out][ccs, t, co2]), exp_val[t]; atol = TEST_ATOL)
        for t ∈ 𝒯)

        # Test that the emissions of the capture unit are the proxy flow, its process
        # emissions, and its energy related emissions minus the captured CO₂
        # Sp1: Large share of the proxy flow remains in periods 1 and 3 (capacity)
        # Sp2: Large share of the proxy flow remains in periods 2 and 4 (capacity)
        # - EMB.constraints_ext_data(m, n::CCSRetroFit, 𝒯::TimeStructure, 𝒫, modeltype::EnergyModel, data::CaptureEnergyEmissions)
        exp_val = StrategicProfile([
            OperationalProfile([1.203, 0.3618, 1.203, 0.57888, 0.28944]),
            OperationalProfile([0.43416, 0.843, 0.21708, 0.843, 0.43416]),
        ])
        @test all(
            isapprox(
                value(m[:emissions_node][ccs, t, co2]),
                exp_val[t];
                atol = TEST_ATOL,
            )
        for t ∈ 𝒯)
    end

    @testset "Retrofit: CaptureProcessEmissions and CCS: CaptureProcessEmissions" begin
        m, case, modeltype = retrofit_optimize(;
            process_data = ExtensionData[
                CaptureProcessEmissions(emi(co2 => 0.5, ch4 => 0.05), 0.9),
            ],
            ccs_data = ExtensionData[
                CaptureProcessEmissions(emi(co2 => 0.5, ch4 => 0.02), 0.9),
            ],
        )
        process, ccs = get_nodes(case)[[2, 3]]
        𝒯 = get_time_struct(case)

        # Reassign the values of the variables
        var_emit_ccs = value.(m[:emissions_node][ccs, :, :])

        # Test that the proxy flow is the capture rate of the process emissions
        # Sp1: Follows the demand, the energy related emissions are not captured
        # Sp2: Follows the demand, the energy related emissions are not captured
        # - EMB.constraints_ext_data(m, n::NetworkNodeWithRetrofit, 𝒯::TimeStructure, 𝒫, modeltype::EnergyModel, data::CaptureProcessEmissions)
        exp_val = StrategicProfile([
            OperationalProfile([4.5, 2.25, 4.5, 3.6, 1.8]),
            OperationalProfile([2.7, 4.05, 1.35, 4.05, 2.7]),
        ])
        @test all(
            isapprox(
                value(m[:flow_out][process, t, proxy]),
                exp_val[t];
                atol = TEST_ATOL,
            )
        for t ∈ 𝒯)

        # Test that the emissions of the retrofit node are the uncaptured process
        # emissions plus the energy related emissions
        # Sp1: Follows the demand
        # Sp2: Follows the demand
        # - EMB.constraints_ext_data(m, n::NetworkNodeWithRetrofit, 𝒯::TimeStructure, 𝒫, modeltype::EnergyModel, data::CaptureProcessEmissions)
        exp_val = StrategicProfile([
            OperationalProfile([4.5, 2.25, 4.5, 3.6, 1.8]),
            OperationalProfile([2.7, 4.05, 1.35, 4.05, 2.7]),
        ])
        @test all(
            isapprox(
                value(m[:emissions_node][process, t, co2]),
                exp_val[t];
                atol = TEST_ATOL,
            )
        for t ∈ 𝒯)

        # Test that the capture unit handles the proxy flow up to its capacity of 3
        # Sp1: Capacity binds in periods 1, 3, and 4, proxy flow in the others
        # Sp2: Capacity binds in periods 2 and 4, proxy flow in the others
        # - EMB.constraints_ext_data(m, n::CCSRetroFit, 𝒯::TimeStructure, 𝒫, modeltype::EnergyModel, data::CaptureProcessEmissions)
        exp_use = StrategicProfile([
            OperationalProfile([3, 2.25, 3, 3, 1.8]),
            OperationalProfile([2.7, 3, 1.35, 3, 2.7]),
        ])
        @test all(
            isapprox(value(m[:cap_use][ccs, t]), exp_use[t]; atol = TEST_ATOL)
        for t ∈ 𝒯)

        # Test that the capture unit captures the capture rate of the handled flue gas
        # and of its process emissions of CO₂
        # Sp1: Follows the handled flue gas
        # Sp2: Follows the handled flue gas
        # - EMB.constraints_ext_data(m, n::CCSRetroFit, 𝒯::TimeStructure, 𝒫, modeltype::EnergyModel, data::CaptureProcessEmissions)
        @test all(
            isapprox(value(m[:flow_out][ccs, t, co2]), 1.35 * exp_use[t]; atol = TEST_ATOL)
        for t ∈ 𝒯)

        # Test that the emissions of the capture unit are the proxy flow, its process
        # emissions, and its energy related emissions minus the captured CO₂
        # Sp1: Large share of the proxy flow remains in periods 1, 3, and 4 (capacity)
        # Sp2: Large share of the proxy flow remains in periods 2 and 4 (capacity)
        # - EMB.constraints_ext_data(m, n::CCSRetroFit, 𝒯::TimeStructure, 𝒫, modeltype::EnergyModel, data::CaptureProcessEmissions)
        exp_val = StrategicProfile([
            OperationalProfile([1.98, 0.36, 1.98, 1.08, 0.288]),
            OperationalProfile([0.432, 1.53, 0.216, 1.53, 0.432]),
        ])
        @test all(
            isapprox(var_emit_ccs[t, co2], exp_val[t]; atol = TEST_ATOL)
        for t ∈ 𝒯)

        # Test that the process emissions of CH₄ of the capture unit are 0.02 per unit of
        # its capacity usage
        # Sp1: Follow the handled flue gas
        # Sp2: Follow the handled flue gas
        # - EMB.constraints_ext_data(m, n::CCSRetroFit, 𝒯::TimeStructure, 𝒫, modeltype::EnergyModel, data::CaptureProcessEmissions)
        @test all(
            isapprox(var_emit_ccs[t, ch4], 0.02 * exp_use[t]; atol = TEST_ATOL)
        for t ∈ 𝒯)
    end

    @testset "Retrofit: CaptureProcessEnergyEmissions and CCS: CaptureProcessEnergyEmissions" begin
        m, case, modeltype = retrofit_optimize(;
            process_data = ExtensionData[
                CaptureProcessEnergyEmissions(emi(co2 => 0.1, ch4 => 0.05), 0.9),
            ],
            ccs_data = ExtensionData[
                CaptureProcessEnergyEmissions(emi(co2 => 0.1, ch4 => 0.02), 0.9),
            ],
        )
        process, ccs = get_nodes(case)[[2, 3]]
        𝒯 = get_time_struct(case)

        # Reassign the values of the variables
        var_emit_ccs = value.(m[:emissions_node][ccs, :, :])

        # Test that the proxy flow is the capture rate of the sum of the energy related
        # emissions and the process emissions
        # Sp1: Follows the demand
        # Sp2: Follows the demand
        # - EMB.constraints_ext_data(m, n::NetworkNodeWithRetrofit, 𝒯::TimeStructure, 𝒫, modeltype::EnergyModel, data::CaptureProcessEnergyEmissions)
        exp_val = StrategicProfile([
            OperationalProfile([4.5, 2.25, 4.5, 3.6, 1.8]),
            OperationalProfile([2.7, 4.05, 1.35, 4.05, 2.7]),
        ])
        @test all(
            isapprox(
                value(m[:flow_out][process, t, proxy]),
                exp_val[t];
                atol = TEST_ATOL,
            )
        for t ∈ 𝒯)

        # Test that the emissions of the retrofit node are the uncaptured share
        # Sp1: Follows the demand
        # Sp2: Follows the demand
        # - EMB.constraints_ext_data(m, n::NetworkNodeWithRetrofit, 𝒯::TimeStructure, 𝒫, modeltype::EnergyModel, data::CaptureProcessEnergyEmissions)
        exp_val = StrategicProfile([
            OperationalProfile([0.5, 0.25, 0.5, 0.4, 0.2]),
            OperationalProfile([0.3, 0.45, 0.15, 0.45, 0.3]),
        ])
        @test all(
            isapprox(
                value(m[:emissions_node][process, t, co2]),
                exp_val[t];
                atol = TEST_ATOL,
            )
        for t ∈ 𝒯)

        # Test that the capture unit handles the proxy flow up to its capacity of 3
        # Sp1: Capacity binds in periods 1, 3, and 4, proxy flow in the others
        # Sp2: Capacity binds in periods 2 and 4, proxy flow in the others
        # - EMB.constraints_ext_data(m, n::CCSRetroFit, 𝒯::TimeStructure, 𝒫, modeltype::EnergyModel, data::CaptureProcessEnergyEmissions)
        exp_use = StrategicProfile([
            OperationalProfile([3, 2.25, 3, 3, 1.8]),
            OperationalProfile([2.7, 3, 1.35, 3, 2.7]),
        ])
        @test all(
            isapprox(value(m[:cap_use][ccs, t]), exp_use[t]; atol = TEST_ATOL)
        for t ∈ 𝒯)

        # Test that the capture unit captures the capture rate of the handled flue gas,
        # its process emissions, and the CO₂ of its own natural gas use
        # Sp1: Follows the handled flue gas
        # Sp2: Follows the handled flue gas
        # - EMB.constraints_ext_data(m, n::CCSRetroFit, 𝒯::TimeStructure, 𝒫, modeltype::EnergyModel, data::CaptureProcessEnergyEmissions)
        @test all(
            isapprox(value(m[:flow_out][ccs, t, co2]), 0.999 * exp_use[t]; atol = TEST_ATOL)
        for t ∈ 𝒯)

        # Test that the emissions of the capture unit are the proxy flow, its process
        # emissions, and its energy related emissions minus the captured CO₂
        # Sp1: Large share of the proxy flow remains in periods 1, 3, and 4 (capacity)
        # Sp2: Large share of the proxy flow remains in periods 2 and 4 (capacity)
        # - EMB.constraints_ext_data(m, n::CCSRetroFit, 𝒯::TimeStructure, 𝒫, modeltype::EnergyModel, data::CaptureProcessEnergyEmissions)
        exp_val = StrategicProfile([
            OperationalProfile([1.833, 0.24975, 1.833, 0.933, 0.1998]),
            OperationalProfile([0.2997, 1.383, 0.14985, 1.383, 0.2997]),
        ])
        @test all(
            isapprox(var_emit_ccs[t, co2], exp_val[t]; atol = TEST_ATOL)
        for t ∈ 𝒯)

        # Test that the process emissions of CH₄ of the capture unit are 0.02 per unit of
        # its capacity usage
        # Sp1: Follow the handled flue gas
        # Sp2: Follow the handled flue gas
        # - EMB.constraints_ext_data(m, n::CCSRetroFit, 𝒯::TimeStructure, 𝒫, modeltype::EnergyModel, data::CaptureProcessEnergyEmissions)
        @test all(
            isapprox(var_emit_ccs[t, ch4], 0.02 * exp_use[t]; atol = TEST_ATOL)
        for t ∈ 𝒯)
    end
end

# Test that the retrofit nodes and `CaptureFlueGas` can be read from and written to input
# files
@testset "Input processing" begin
    @testset "Reading" begin
        # Create the case data
        case, modeltype = retrofit_case()
        𝒯 = get_time_struct(case)
        case_data = EMInp.CaseData(𝒯, get_products(case), modeltype)

        # Test that the retrofit node is created with its capture data
        # - EMInp.create_single_node(node_type::Union{Type{RefNetworkNodeRetrofit},Type{CCSRetroFit}}, id, node_data::Dict, case_data::AbstractCaseData, storyline::AbstractStoryline, modeltype::EnergyModel)
        node_data = Dict(
            "type" => "RefNetworkNodeRetrofit",
            "capacity" => 10,
            "OPEX_variable" => 5.5,
            "OPEX_fixed" => 0,
            "input" => Dict("NG" => 2),
            "output" => Dict("Power" => 1, "Heat" => 0.5),
            "resource_co2_proxy" => "CO₂ proxy",
            "additional_data" => ["EmissionsData"],
            "emissions_type" => "CaptureEnergyEmissions",
            "emissions_process" => Dict("CH₄" => 0.05),
            "emissions_CO2_capture" => 0.9,
        )
        args = ("process", node_data, case_data, BaseStoryline(), modeltype)
        n = EMInp.create_single_node(EMInp.NODE_MAP["RefNetworkNodeRetrofit"], args...)
        n_ref = get_nodes(case)[2]
        fnames = fieldnames(RefNetworkNodeRetrofit)
        data = only(EMB.node_data(n))
        data_ref = only(EMB.node_data(n_ref))
        @test typeof(n) == typeof(n_ref)
        @test all(
            getproperty(n, field) == getproperty(n_ref, field)
        for field ∈ fnames if field ≠ :data)
        @test isa(data, CaptureEnergyEmissions)
        @test co2_capture(data) == co2_capture(data_ref)
        @test all(
            process_emissions(data, ch4, t) == process_emissions(data_ref, ch4, t)
        for t ∈ 𝒯)

        # Test that the capture unit is created with its capture data
        # - EMInp.create_single_node(node_type::Union{Type{RefNetworkNodeRetrofit},Type{CCSRetroFit}}, id, node_data::Dict, case_data::AbstractCaseData, storyline::AbstractStoryline, modeltype::EnergyModel)
        # - EMInp.create_emission_data(data_type::Type{CaptureFlueGas}, element_type, node_data::Dict, case_data::AbstractCaseData, modeltype::EnergyModel)
        node_data = Dict(
            "type" => "CCSRetroFit",
            "capacity" => 3,
            "OPEX_variable" => 0.5,
            "OPEX_fixed" => 1,
            "input" => Dict("NG" => 0.05),
            "output" => Dict("CO₂" => 0),
            "resource_co2_proxy" => "CO₂ proxy",
            "additional_data" => ["EmissionsData"],
            "emissions_type" => "CaptureFlueGas",
            "emissions_process" => Dict("CH₄" => 0.02),
            "emissions_CO2_capture" => 0.9,
        )
        args = ("ccs", node_data, case_data, BaseStoryline(), modeltype)
        n = EMInp.create_single_node(EMInp.NODE_MAP["CCSRetroFit"], args...)
        n_ref = get_nodes(case)[3]
        fnames = fieldnames(CCSRetroFit)
        data = only(EMB.node_data(n))
        data_ref = only(EMB.node_data(n_ref))
        @test typeof(n) == typeof(n_ref)
        @test all(
            getproperty(n, field) == getproperty(n_ref, field)
        for field ∈ fnames if field ≠ :data)
        @test isa(data, CaptureFlueGas{TimeProfile})
        @test co2_capture(data) == co2_capture(data_ref)
        @test all(
            process_emissions(data, ch4, t) == process_emissions(data_ref, ch4, t)
        for t ∈ 𝒯)

        # Test that `CaptureFlueGas` is created without process emissions if they are not
        # given
        # - EMInp.create_emission_data(data_type::Type{CaptureFlueGas}, element_type, node_data::Dict, case_data::AbstractCaseData, modeltype::EnergyModel)
        delete!(node_data, "emissions_process")
        n = EMInp.create_single_node(EMInp.NODE_MAP["CCSRetroFit"], args...)
        data = only(EMB.node_data(n))
        @test isa(data, CaptureFlueGas{Float64})
        @test isempty(process_emissions(data))
        @test co2_capture(data) == 0.9

        # Test that an integer capture rate is read as `CaptureFlueGas`
        # - EMInp.create_emission_data(data_type::Type{CaptureFlueGas}, element_type, node_data::Dict, case_data::AbstractCaseData, modeltype::EnergyModel)
        node_data = Dict{String,Any}("emissions_CO2_capture" => 1)
        data = EMInp.create_emission_data(
            CaptureFlueGas, CCSRetroFit, node_data, case_data, modeltype,
        )
        @test isa(data, CaptureFlueGas)
        @test co2_capture(data) == 1.0
        node_data["emissions_process"] = Dict("CH₄" => 0.02)
        data = EMInp.create_emission_data(
            CaptureFlueGas, CCSRetroFit, node_data, case_data, modeltype,
        )
        @test isa(data, CaptureFlueGas)
        @test co2_capture(data) == 1.0
    end

    @testset "Writing" begin
        # Write the input files of the case and read them again
        case, modeltype = retrofit_case()
        𝒯 = get_time_struct(case)
        dir = mktempdir()
        casename = "case_retro"
        create_input_files(case, modeltype, dir; casename, profile_threshold = 3)
        case_inp, _ = setup_case(dir, OperationalModel, 𝒯, BaseCase(casename))

        # Test that the retrofit node and the capture unit are read with the CO₂ proxy and
        # the values of the case
        # - EMInp.add_additional_fields!(map::OrderedDict{String,Any}, ::Union{CCSRetroFit,NetworkNodeWithRetrofit})
        @testset "$(nameof(typeof(n_ref)))" for n_ref ∈ get_nodes(case)[2:3]
            n = only(filter(n -> n.id == n_ref.id, get_nodes(case_inp)))
            data = only(node_data(n))
            data_ref = only(node_data(n_ref))
            @test typeof(n) == typeof(n_ref)
            @test capacity(n) == capacity(n_ref)
            @test opex_var(n) == opex_var(n_ref)
            @test opex_fixed(n) == opex_fixed(n_ref)
            @test issetequal(inputs(n), inputs(n_ref))
            @test all(inputs(n, p) == inputs(n_ref, p) for p ∈ inputs(n_ref))
            @test issetequal(outputs(n), outputs(n_ref))
            @test all(outputs(n, p) == outputs(n_ref, p) for p ∈ outputs(n_ref))
            @test EMC.co2_proxy(n) == EMC.co2_proxy(n_ref)
            @test nameof(typeof(data)) == nameof(typeof(data_ref))
            @test co2_capture(data) == co2_capture(data_ref)
            @test all(
                process_emissions(data, ch4, t) == process_emissions(data_ref, ch4, t)
            for t ∈ 𝒯)
        end
    end
end

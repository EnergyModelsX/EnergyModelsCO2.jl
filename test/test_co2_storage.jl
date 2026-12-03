# Declare all resources of the case
power = ResourceCarrier("Power", 0.0)
co2 = ResourceEmit("CO₂", 1.0)
ch4 = ResourceEmit("CH₄", 0.0)

"""
    co2_stor_modeltype(co2_price; invest = false)

Create the model type of the `CO2Storage` tests with the CO₂ price `co2_price`. The emission
limits are not binding and CH₄ is free of cost. An `InvestmentModel` without discounting is
created if `invest = true`.
"""
function co2_stor_modeltype(co2_price; invest = false)
    limit = Dict(co2 => FixedProfile(1000), ch4 => FixedProfile(1000))
    price = Dict(co2 => co2_price, ch4 => FixedProfile(0))
    return invest ? InvestmentModel(limit, price, co2, 0.0) :
           OperationalModel(limit, price, co2)
end

"""
    co2_stor_case(; kwargs...)

Create the `Case` and `modeltype` for the `CO2Storage` tests. A `CO2Source` with a negative
variable OPEX (a revenue of 10 per unit) supplies 9 units of CO₂ per unit time and a
`RefSource` supplies the additional input `power`. The storage cannot be emptied, so it
either stores the CO₂ or emits it against the emission price.

The default case stores all CO₂. It has four strategic periods of the durations 2, 3, 1,
and 4 with four operational periods each, a charge capacity of 10 above the supply, a level
capacity of 20000 that is not binding, and a constant emission price of 20 that exceeds
the variable OPEX of 2 of the storage.
"""
function co2_stor_case(;
    𝒯 = TwoLevel([2, 3, 1, 4], SimpleTimes(4, 1); op_per_strat = 4),
    charge = StorCapOpex(FixedProfile(10), FixedProfile(2), FixedProfile(1)),
    level = StorCap(FixedProfile(20000)),
    data = ExtensionData[],
    modeltype = co2_stor_modeltype(FixedProfile(20)),
    behavior = EMC.AccumulatingStrategic,
)
    # Define the different resources
    𝒫 = [co2, power, ch4]

    # Create the nodes
    co2_source = CO2Source(
        "CO2 source",
        FixedProfile(9),
        FixedProfile(-10),
        FixedProfile(1),
        Dict(co2 => 1),
    )
    co2_storage = CO2Storage{behavior}(
        "storage",
        charge,
        level,
        co2,
        Dict(co2 => 1, power => 0.02),
        data,
    )
    el_source = RefSource(
        "el source",
        FixedProfile(100),
        FixedProfile(0),
        FixedProfile(1),
        Dict(power => 1),
    )
    𝒩 = [co2_source, co2_storage, el_source]

    # Connect the nodes
    ℒ = [
        Direct("CO2 source-storage", co2_source, co2_storage),
        Direct("el source-storage", el_source, co2_storage),
    ]

    # Input data structure
    case = Case(𝒯, 𝒫, [𝒩, ℒ])

    return case, modeltype
end

function co2_stor_model(; kwargs...)
    case, modeltype = co2_stor_case(; kwargs...)
    m = create_model(case, modeltype)
    return m, case, modeltype
end

# Test that the fields of a `CO2Storage` are correctly checked
# - EMB.check_node(n::CO2Storage, 𝒯::TimeStructure, modeltype::EnergyModel, check_timeprofiles::Bool)
@testset "Check functions" begin
    # Set the global to true to suppress the error message
    EMB.TEST_ENV = true

    # Test that the default checks are called through a negative capacity
    @test_throws AssertionError co2_stor_model(; level = StorCap(FixedProfile(-1000)))

    # Test that `EmissionsData`, including `CaptureData`, in `data` is not allowed
    @test_throws AssertionError co2_stor_model(; data = [EmissionsEnergy()])
    @test_throws AssertionError co2_stor_model(; data = [CaptureEnergyEmissions(0.9)])

    # Test that `AccumulatingEmissions` results in a warning. The warning is only given once
    # per Julia session (`maxlog = 1`).
    @test_logs (:warn, r"AccumulatingEmissions") match_mode = :any co2_stor_model(;
        behavior = AccumulatingEmissions,
    )

    # Set the global to false to allow for error messages again
    EMB.TEST_ENV = false
end

# Test that the utility functions of a `CO2Storage` return the correct values
@testset "Utility functions" begin
    # Extract the node and the time structure of the case
    case, modeltype = co2_stor_case()
    storage = get_nodes(case)[2]
    𝒯 = get_time_struct(case)
    𝒯ᴵⁿᵛ = strategic_periods(𝒯)

    @testset "Identification functions" begin
        # Functions of EnergyModelsBase
        @test !EMB.has_capacity(storage)
        @test EMB.has_opex(storage)
        @test EMB.has_input(storage)
        @test EMB.has_charge(storage)
        @test EMB.has_charge_cap(storage)
        @test EMB.has_charge_OPEX_fixed(storage)
        @test EMB.has_charge_OPEX_var(storage)
        @test !EMB.has_discharge(storage)
        @test !EMB.has_discharge_cap(storage)
        @test !EMB.has_discharge_OPEX_fixed(storage)
        @test !EMB.has_discharge_OPEX_var(storage)
        @test !EMB.has_level_OPEX_fixed(storage)
        @test !EMB.has_level_OPEX_var(storage)

        # New methods of the package for functions of EnergyModelsBase
        @test EMB.has_emissions(storage)
        @test !EMB.has_output(storage)
    end

    @testset "Extraction functions" begin
        # Functions of EnergyModelsBase
        @test isa(charge(storage), StorCapOpex)
        @test capacity(charge(storage)) == FixedProfile(10)
        @test all(capacity(charge(storage), t) == 10 for t ∈ 𝒯)
        @test opex_var(charge(storage)) == FixedProfile(2)
        @test all(opex_var(charge(storage), t) == 2 for t ∈ 𝒯)
        @test opex_fixed(charge(storage)) == FixedProfile(1)
        @test all(opex_fixed(charge(storage), t_inv) == 1 for t_inv ∈ 𝒯ᴵⁿᵛ)
        @test isa(level(storage), StorCap)
        @test capacity(level(storage)) == FixedProfile(20000)
        @test all(capacity(level(storage), t) == 20000 for t ∈ 𝒯)
        @test issetequal(inputs(storage), [co2, power])
        @test inputs(storage, co2) == 1
        @test inputs(storage, power) == 0.02
        @test storage_resource(storage) == co2
        @test isempty(node_data(storage))

        # New methods of the package for functions of EnergyModelsBase
        @test outputs(storage) == Resource[]
        @test all(outputs(storage, p) == 0 for p ∈ [co2, power])
    end
end

# Test that all constructors of a `CO2Storage` result in the same node
@testset "Constructor methods" begin
    charge = StorCapOpex(FixedProfile(10), FixedProfile(2), FixedProfile(1))
    level = StorCap(FixedProfile(20000))
    input = Dict(co2 => 1, power => 0.02)
    args = ("storage", charge, level, co2, input)
    data = ExtensionData[EmissionsEnergy()]
    fnames = fieldnames(CO2Storage)

    # Test the constructors without `data` and with an empty `data`, which select the
    # behavior `AccumulatingStrategic` if it is not given, against the inner constructor
    n_ref = CO2Storage{EMC.AccumulatingStrategic}(args..., ExtensionData[])
    n_def = CO2Storage{EMC.AccumulatingStrategic}(args...)
    @test all(getproperty(n_def, field) == getproperty(n_ref, field) for field ∈ fnames)
    n_def = CO2Storage(args...)
    @test typeof(n_def) == typeof(n_ref)
    @test all(getproperty(n_def, field) == getproperty(n_ref, field) for field ∈ fnames)
    n_def = CO2Storage(args..., ExtensionData[])
    @test typeof(n_def) == typeof(n_ref)
    @test all(getproperty(n_def, field) == getproperty(n_ref, field) for field ∈ fnames)

    # Test the constructor with `data`, which selects the behavior `AccumulatingStrategic`
    n_ref = CO2Storage{EMC.AccumulatingStrategic}(args..., data)
    n_def = CO2Storage(args..., data)
    @test typeof(n_def) == typeof(n_ref)
    @test all(getproperty(n_def, field) == getproperty(n_ref, field) for field ∈ fnames)

    # Test the legacy constructors, which drop the field `output`
    @testset "Legacy constructors" begin
        n_ref = CO2Storage{EMC.AccumulatingStrategic}(args..., ExtensionData[])
        legacy_args = (
            "storage",
            FixedProfile(10),
            FixedProfile(20000),
            FixedProfile(2),
            FixedProfile(1),
            co2,
            input,
        )
        n_leg = @test_logs (:warn, r"The used implementation of a `CO2Storage`") CO2Storage(
            legacy_args...,
            Dict(co2 => 0),
            ExtensionData[],
        )
        @test typeof(n_leg) == typeof(n_ref)
        @test all(getproperty(n_leg, field) == getproperty(n_ref, field) for field ∈ fnames)
    end
end

# Test that the constraints of a `CO2Storage` are correctly implemented
@testset "Constraint implementation" begin
    function co2_stor_standard_test(m, case)
        # Extract the individual elements
        n = get_nodes(case)[2]
        𝒯 = get_time_struct(case)
        𝒯ᴵⁿᵛ = strategic_periods(𝒯)
        𝒫ᵉᵐ = [p for p ∈ get_products(case) if isa(p, ResourceEmit) && p ≠ co2]

        # Reassign the values of the variables
        var_charge = value.(m[:stor_charge_use][n, :])
        var_level = value.(m[:stor_level][n, :])
        var_Δ_op = value.(m[:stor_level_Δ_op][n, :])
        var_level_inst = value.(m[:stor_level_inst][n, :])
        var_emit = value.(m[:emissions_node][n, :, :])
        var_in = value.(m[:flow_in][n, :, :])

        # Test that the variable for the increase in the level is declared once per
        # strategic period
        # - EMB.variables_node(m, 𝒩::Vector{<:CO2Storage}, 𝒯::TimeStructure, modeltype::EnergyModel)
        @test length(m[:stor_level_Δ_sp]) == length(𝒯ᴵⁿᵛ)
        @test all((n, t_inv) ∈ keys(m[:stor_level_Δ_sp]) for t_inv ∈ 𝒯ᴵⁿᵛ)

        # Test that the change in the level equals the charge usage, is non-negative, and
        # that its sum scaled to a strategic period is the increase in the level
        # - EMB.constraints_level_aux(m, n::CO2Storage, 𝒯::TimeStructure, 𝒫, modeltype::EnergyModel)
        @test all(
            isapprox(var_Δ_op[t], var_charge[t]; atol = TEST_ATOL)
        for t ∈ 𝒯)
        @test all(lower_bound(m[:stor_level_Δ_op][n, t]) == 0 for t ∈ 𝒯)
        @test all(
            isapprox(
                value(m[:stor_level_Δ_sp][n, t_inv]),
                sum(var_Δ_op[t] * EMB.scale_op_sp(t_inv, t) for t ∈ t_inv);
                atol = TEST_ATOL,
            )
        for t_inv ∈ 𝒯ᴵⁿᵛ)

        # Test that the emissions of the stored resource are non-negative, all other
        # emissions and the discharge are fixed to 0
        # - EMB.create_node(m, n::CO2Storage, 𝒯::TimeStructure, 𝒫, modeltype::EnergyModel)
        @test all(lower_bound(m[:emissions_node][n, t, co2]) == 0 for t ∈ 𝒯)
        @test all(
            is_fixed(m[:emissions_node][n, t, p]) && var_emit[t, p] == 0
        for t ∈ 𝒯, p ∈ 𝒫ᵉᵐ)
        @test all(
            is_fixed(m[:stor_discharge_use][n, t]) &&
            value(m[:stor_discharge_use][n, t]) == 0
        for t ∈ 𝒯)

        # Test that the inflow of the stored resource is either stored or emitted and that
        # the additional input is proportional to the charge usage
        # - EMB.create_node(m, n::CO2Storage, 𝒯::TimeStructure, 𝒫, modeltype::EnergyModel)
        @test all(
            isapprox(
                var_in[t, co2],
                var_charge[t] + var_emit[t, co2];
                atol = TEST_ATOL,
            )
        for t ∈ 𝒯)
        @test all(
            isapprox(
                var_in[t, power],
                inputs(n, power) * var_charge[t];
                atol = TEST_ATOL,
            )
        for t ∈ 𝒯)

        # Test that the level in the first operational period of a strategic period is the
        # change in this period on top of the previous level, which is 0 in the first
        # strategic period and the start of the previous strategic period extended by its
        # increase afterwards
        # - EMB.previous_level(m, n::CO2Storage{AccumulatingStrategic}, prev_pers::PreviousPeriods{Nothing,Nothing,Nothing}, cyclic_pers::CyclicPeriods, modeltype::EnergyModel)
        # - EMB.previous_level(m, n::CO2Storage{AccumulatingStrategic}, prev_pers::PreviousPeriods{<:TS.AbstractStrategicPeriod,Nothing,Nothing}, cyclic_pers::CyclicPeriods, modeltype::EnergyModel)
        @test all(
            isapprox(
                var_level[first(t_osc)],
                (
                    isnothing(t_inv_prev) ? 0 :
                    var_level[first(t_inv_prev)] -
                    var_Δ_op[first(t_inv_prev)] * duration(first(t_inv_prev)) +
                    value(m[:stor_level_Δ_sp][n, t_inv_prev]) * duration_strat(t_inv_prev)
                ) + var_Δ_op[first(t_osc)] * duration(first(t_osc));
                atol = TEST_ATOL,
            )
        for (t_inv_prev, t_inv) ∈ withprev(𝒯ᴵⁿᵛ)
            for t_osc ∈ opscenarios(first(repr_periods(t_inv))))

        # Test that the level and the charge usage stay below the installed capacities and
        # that the increases of all previous strategic periods, extended to their
        # duration, stay below the installed level
        # - EMB.constraints_capacity(m, n::CO2Storage, 𝒯::TimeStructure, modeltype::EnergyModel)
        @test all(var_level[t] ≲ var_level_inst[t] for t ∈ 𝒯)
        @test all(
            var_charge[t] ≲ value(m[:stor_charge_inst][n, t])
        for t ∈ 𝒯)
        @test all(
            sum(
                value(m[:stor_level_Δ_sp][n, t_inv_2]) * duration_strat(t_inv_2)
            for t_inv_2 ∈ 𝒯ᴵⁿᵛ if t_inv_2 ≤ t_inv_1) ≲ var_level_inst[first(t_inv_1)]
        for t_inv_1 ∈ 𝒯ᴵⁿᵛ)
    end

    # Create, optimize, and test the model through the standard tests
    co2_stor_optimize =
        (; kwargs...) -> element_optimize(co2_stor_model, co2_stor_standard_test; kwargs...)

    @testset "Base case" begin
        # Create and optimize the model
        m, case, modeltype = co2_stor_optimize()
        n = get_nodes(case)[2]
        𝒯 = get_time_struct(case)
        𝒯ᴵⁿᵛ = strategic_periods(𝒯)

        # Test the charge usage, which is the supply as the emission price exceeds the
        # variable OPEX of the storage and the capacities do not bind
        # Sp1-Sp4: all CO₂ of the supply is charged
        # - EMB.create_node(m, n::CO2Storage, 𝒯::TimeStructure, 𝒫, modeltype::EnergyModel)
        exp_use = 9
        @test all(
            isapprox(value(m[:stor_charge_use][n, t]), exp_use; atol = TEST_ATOL)
        for t ∈ 𝒯)

        # Test the increase in the level per strategic period
        # Sp1-Sp4: the charge in the 4 operational periods
        # - EMB.constraints_level_aux(m, n::CO2Storage, 𝒯::TimeStructure, 𝒫, modeltype::EnergyModel)
        @test all(
            isapprox(value(m[:stor_level_Δ_sp][n, t_inv]), 36; atol = TEST_ATOL)
        for t_inv ∈ 𝒯ᴵⁿᵛ)

        # Test the level of the storage, which chains the carry-over over all strategic
        # periods
        # Sp1: accumulation of the supply from the empty storage
        # Sp2: starts at 36 * 2 = 72, the increase of sp1 extended to its length
        # Sp3: starts at 72 + 36 * 3 = 180
        # Sp4: starts at 180 + 36 * 1 = 216
        # - EMB.previous_level(m, n::CO2Storage{AccumulatingStrategic}, prev_pers::PreviousPeriods{Nothing,Nothing,Nothing}, cyclic_pers::CyclicPeriods, modeltype::EnergyModel)
        # - EMB.previous_level(m, n::CO2Storage{AccumulatingStrategic}, prev_pers::PreviousPeriods{<:TS.AbstractStrategicPeriod,Nothing,Nothing}, cyclic_pers::CyclicPeriods, modeltype::EnergyModel)
        exp_val = StrategicProfile([
            OperationalProfile([9, 18, 27, 36]),
            OperationalProfile([81, 90, 99, 108]),
            OperationalProfile([189, 198, 207, 216]),
            OperationalProfile([225, 234, 243, 252]),
        ])
        @test all(
            isapprox(value(m[:stor_level][n, t]), exp_val[t]; atol = TEST_ATOL)
        for t ∈ 𝒯)

        # Test that no CO₂ is emitted
        # Sp1-Sp4: all CO₂ is stored
        # - EMB.create_node(m, n::CO2Storage, 𝒯::TimeStructure, 𝒫, modeltype::EnergyModel)
        @test all(
            isapprox(value(m[:emissions_node][n, t, co2]), 0; atol = TEST_ATOL)
        for t ∈ 𝒯)

        # Test the inflow, which is the supply of CO₂ and the additional input power that
        # is proportional to the charge usage
        # Sp1-Sp4: supply of 9 and 0.02 power per unit of charge
        # - EMB.create_node(m, n::CO2Storage, 𝒯::TimeStructure, 𝒫, modeltype::EnergyModel)
        exp_fac = Dict(co2 => 1, power => 0.02)
        @test all(
            isapprox(value(m[:flow_in][n, t, p]), exp_fac[p] * exp_use; atol = TEST_ATOL)
        for t ∈ 𝒯, p ∈ [co2, power])

        # Test that the installed capacities are fixed to the capacities of the node
        # - EMB.constraints_capacity(m, n::CO2Storage, 𝒯::TimeStructure, modeltype::EnergyModel)
        @test all(is_fixed(m[:stor_charge_inst][n, t]) for t ∈ 𝒯)
        @test all(value(m[:stor_charge_inst][n, t]) == 10 for t ∈ 𝒯)
        @test all(is_fixed(m[:stor_level_inst][n, t]) for t ∈ 𝒯)
        @test all(value(m[:stor_level_inst][n, t]) == 20000 for t ∈ 𝒯)

        # Test the variable OPEX, which are the charge usage times the variable OPEX of the
        # charge capacity, summed over the operational periods (scaling factor 1)
        # Sp1-Sp4: 2 * 9 * 4 operational periods
        # - EMB.constraints_opex_var(m, n::Storage, 𝒯ᴵⁿᵛ, modeltype::EnergyModel)
        @test all(
            isapprox(value(m[:opex_var][n, t_inv]), 72; atol = TEST_ATOL)
        for t_inv ∈ 𝒯ᴵⁿᵛ)

        # Test the fixed OPEX, which are applied to the installed charge capacity
        # Sp1-Sp4: 1 * 10
        # - EMB.constraints_opex_fixed(m, n::Storage, 𝒯ᴵⁿᵛ, modeltype::EnergyModel)
        @test all(
            isapprox(value(m[:opex_fixed][n, t_inv]), 10; atol = TEST_ATOL)
        for t_inv ∈ 𝒯ᴵⁿᵛ)

        # Test the objective, which is the negated sum of the OPEX of each strategic period
        # times its length
        # OPEX per strategic period: revenue of the source -10 * 9 * 4 = -360, its fixed
        # OPEX of 9, fixed OPEX of the power source of 100, and OPEX of the storage
        # 2 * 9 * 4 = 72 and 1 * 10 = 10, i.e., -169
        @test objective_value(m) ≈ -(-169 * (2 + 3 + 1 + 4))
    end

    @testset "Binding charge and level capacity" begin
        # Create and optimize the model with a charge capacity of 4 below the supply of 9,
        # a level capacity of 112, and an emission price per strategic period below the
        # revenue of 10 of the source (supply of 9 in all periods)
        # A unit of level capacity saves the price minus the variable OPEX of 2, so it is
        # used in the order of the prices sp4, sp2, sp3, sp1
        charge = StorCapOpex(FixedProfile(4), FixedProfile(2), FixedProfile(1))
        level = StorCap(FixedProfile(112))
        modeltype = co2_stor_modeltype(StrategicProfile([4, 8, 6, 9]))
        m, case, modeltype = co2_stor_optimize(; charge, level, modeltype)
        n = get_nodes(case)[2]
        𝒯ᴵⁿᵛ = strategic_periods(get_time_struct(case))
        t_invs_cap = collect(𝒯ᴵⁿᵛ)[[2, 4]]

        # Test the charge usage at the charge capacity in the strategic periods that fill
        # the level capacity
        # Sp2: second highest price, charge at the capacity in all periods
        # Sp4: highest price, charge at the capacity in all periods
        # - EMB.constraints_capacity(m, n::CO2Storage, 𝒯::TimeStructure, modeltype::EnergyModel)
        @test all(
            isapprox(value(m[:stor_charge_use][n, t]), 4; atol = TEST_ATOL)
        for t_inv ∈ t_invs_cap for t ∈ t_inv)

        # Test the accumulated level at the level capacity
        # Sp2 and sp4: 4 * 4 = 16 per strategic period, counted with the durations 3 and 4,
        #              i.e., 48 + 64 = 112; sp1 and sp3 do not charge
        # - EMB.constraints_capacity(m, n::CO2Storage, 𝒯::TimeStructure, modeltype::EnergyModel)
        @test sum(
            value(m[:stor_level_Δ_sp][n, t_inv]) * duration_strat(t_inv)
        for t_inv ∈ 𝒯ᴵⁿᵛ) ≈ 112
    end

    @testset "Operational scenarios and representative periods" begin
        # Create and optimize the model with 2 operational scenarios or 2 representative
        # periods of 2 operational periods of duration 2 and 2 strategic periods of length 3
        ops = SimpleTimes(2, 2)
        oscs = OperationalScenarios(2, [ops, ops], [0.3, 0.7])
        reps = RepresentativePeriods(2, 1, [0.5, 0.5], [ops, ops])
        cases = [
            (
                "OperationalScenarios",
                TwoLevel(2, 3, oscs; op_per_strat = 4),
                # Both scenarios start at the same level, which differs between the
                # strategic periods
                # Sp1: accumulation of the supply from the empty storage
                # Sp2: starts at the level at the end of sp1 extended to its length
                StrategicProfile([
                    ScenarioProfile([
                        OperationalProfile([18, 36]),
                        OperationalProfile([18, 36]),
                    ]),
                    ScenarioProfile([
                        OperationalProfile([126, 144]),
                        OperationalProfile([126, 144]),
                    ]),
                ]),
                # The increase is the probability-weighted sum over both scenarios
                36,
            ),
            (
                "RepresentativePeriods",
                TwoLevel(2, 3, reps; op_per_strat = 8),
                # The second representative period starts at the level at the end of the
                # first one plus its increase
                # Sp1: accumulation of the supply from the empty storage
                # Sp2: starts at the level at the end of sp1 extended to its length
                StrategicProfile([
                    RepresentativeProfile([
                        OperationalProfile([18, 36]),
                        OperationalProfile([54, 72]),
                    ]),
                    RepresentativeProfile([
                        OperationalProfile([234, 252]),
                        OperationalProfile([270, 288]),
                    ]),
                ]),
                # The increase is the sum over both representative periods
                72,
            ),
        ]

        @testset "$name" for (name, 𝒯, exp_lev, exp_Δ) ∈ cases
            m, case, modeltype = co2_stor_optimize(; 𝒯)
            n = get_nodes(case)[2]
            𝒯ᴵⁿᵛ = strategic_periods(𝒯)

            # Test the level and its increase in the strategic periods
            # - EMB.previous_level(m, n::CO2Storage{AccumulatingStrategic}, prev_pers::PreviousPeriods{Nothing,Nothing,Nothing}, cyclic_pers::CyclicPeriods, modeltype::EnergyModel)
            # - EMB.previous_level(m, n::CO2Storage{AccumulatingStrategic}, prev_pers::PreviousPeriods{<:TS.AbstractStrategicPeriod,Nothing,Nothing}, cyclic_pers::CyclicPeriods, modeltype::EnergyModel)
            @test all(
                isapprox(value(m[:stor_level][n, t]), exp_lev[t]; atol = TEST_ATOL)
            for t ∈ 𝒯)
            @test all(
                isapprox(value(m[:stor_level_Δ_sp][n, t_inv]), exp_Δ; atol = TEST_ATOL)
            for t_inv ∈ 𝒯ᴵⁿᵛ)
        end
    end

    @testset "Investments" begin
        # Create and optimize the model with investments in both capacities of the storage,
        # which start at 0
        # The emission price of 5 and the variable OPEX of 2 imply a saving of 3 per unit
        # stored
        # The charge capacity serves both strategic periods and costs 15, so it is built
        # in sp1
        # The level capacity is cheaper in sp2 (1.5 instead of 2), so it is built as late
        # as the storage requires it
        inv_data = StorageInvData(
            charge = NoStartInvData(
                FixedProfile(15),
                FixedProfile(20),
                ContinuousInvestment(FixedProfile(0), FixedProfile(20)),
            ),
            level = NoStartInvData(
                StrategicProfile([2, 1.5]),
                FixedProfile(300),
                ContinuousInvestment(FixedProfile(0), FixedProfile(300)),
            ),
        )
        charge = StorCapOpex(FixedProfile(0), FixedProfile(2), FixedProfile(1))
        level = StorCap(FixedProfile(0))
        data = ExtensionData[inv_data]
        modeltype = co2_stor_modeltype(FixedProfile(5); invest = true)
        𝒯 = TwoLevel([2, 3], SimpleTimes([1, 2, 1]); op_per_strat = 4)
        m, case, modeltype = co2_stor_optimize(; 𝒯, charge, level, data, modeltype)
        n = get_nodes(case)[2]
        𝒯 = get_time_struct(case)
        𝒯ᴵⁿᵛ = strategic_periods(𝒯)

        # Test the investments in the charge capacity, with the supply of 9 charged in all
        # operational periods
        # Sp1: one unit saves 3 * 4 * (2 + 3) = 60 in both sp, costs 1 * (2 + 3) = 5 of
        #      fixed OPEX and requires 8 + 12 units of level capacity at 2 and 1.5, i.e.,
        #      34, so the net 21 exceeds the capex of 15 and 9 units are built
        # Sp2: no investment, as the saving of 3 * 4 * 3 = 36 per unit does not pay the
        #      level capacity of 20 units
        # - EMB.constraints_capacity(m, n::CO2Storage, 𝒯::TimeStructure, modeltype::EnergyModel)
        exp_add = StrategicProfile([9, 0])
        @test all(
            isapprox(value(m[:stor_charge_add][n, t_inv]), exp_add[t_inv]; atol = TEST_ATOL)
        for t_inv ∈ 𝒯ᴵⁿᵛ)
        @test all(
            isapprox(value(m[:stor_charge_inst][n, t]), 9; atol = TEST_ATOL)
        for t ∈ 𝒯)
        @test all(
            isapprox(
                value(m[:stor_charge_capex][n, t_inv]),
                15 * exp_add[t_inv];
                atol = TEST_ATOL,
            )
        for t_inv ∈ 𝒯ᴵⁿᵛ)

        # Test the investments in the level capacity
        # Sp1: the capacity for the increase of 36, which counts with the length of sp1 in
        #      the accumulated bound
        # Sp2: the capacity that the accumulated bound requires in addition, built at the
        #      lower capex
        # - EMB.constraints_capacity(m, n::CO2Storage, 𝒯::TimeStructure, modeltype::EnergyModel)
        exp_add = StrategicProfile([72, 108])
        @test all(
            isapprox(value(m[:stor_level_add][n, t_inv]), exp_add[t_inv]; atol = TEST_ATOL)
        for t_inv ∈ 𝒯ᴵⁿᵛ)
        exp_val = StrategicProfile([72, 180])
        @test all(
            isapprox(value(m[:stor_level_inst][n, t]), exp_val[t]; atol = TEST_ATOL)
        for t ∈ 𝒯)
        exp_capex = StrategicProfile([2, 1.5])
        @test all(
            isapprox(
                value(m[:stor_level_capex][n, t_inv]),
                exp_capex[t_inv] * exp_add[t_inv];
                atol = TEST_ATOL,
            )
        for t_inv ∈ 𝒯ᴵⁿᵛ)

        # Test that all CO₂ is stored with the invested capacities
        # - EMB.constraints_capacity(m, n::CO2Storage, 𝒯::TimeStructure, modeltype::EnergyModel)
        exp_val = StrategicProfile([
            OperationalProfile([9, 27, 36]),
            OperationalProfile([81, 99, 108]),
        ])
        @test all(
            isapprox(value(m[:stor_level][n, t]), exp_val[t]; atol = TEST_ATOL)
        for t ∈ 𝒯)
        @test all(
            isapprox(value(m[:emissions_node][n, t, co2]), 0; atol = TEST_ATOL)
        for t ∈ 𝒯)

        # Test the objective, which is the negated sum of the OPEX of each strategic period
        # times its length and the capex
        # OPEX per strategic period: revenue of the source -10 * 9 * 4 = -360, its fixed
        # OPEX of 9, fixed OPEX of the power source of 100, and OPEX of the storage
        # 2 * 9 * 4 = 72 and 1 * 9 = 9, i.e., -170
        # Capex: 135 + 144 + 162 = 441
        @test objective_value(m) ≈ -(-170 * 2 - 170 * 3 + 441)
    end
end

# Test that a `CO2Storage` can be read from and written to input files
@testset "Input processing" begin
    @testset "Reading" begin
        # Create the case data
        case, modeltype = co2_stor_case()
        case_data = EMInp.CaseData(get_time_struct(case), get_products(case), modeltype)
        n_ref = get_nodes(case)[2]
        fnames = fieldnames(CO2Storage)

        # Test that the node is created with the given storage behavior
        # - EMInp.create_single_node(node_type::Type{CO2Storage}, id, node_data::Dict, case_data::AbstractCaseData, storyline::AbstractStoryline, modeltype::EnergyModel)
        node_data = Dict(
            "type" => "CO2Storage",
            "storage_behavior" => "AccumulatingStrategic",
            "charge_parameters_type" => "StorCapOpex",
            "charge_capacity" => 10,
            "charge_OPEX_variable" => 2,
            "charge_OPEX_fixed" => 1,
            "level_parameters_type" => "StorCap",
            "level_capacity" => 20000,
            "resource_stored" => "CO₂",
            "input" => Dict("CO₂" => 1, "Power" => 0.02),
        )
        args = ("storage", node_data, case_data, BaseStoryline(), modeltype)
        n = EMInp.create_single_node(EMInp.NODE_MAP["CO2Storage"], args...)
        @test typeof(n) == typeof(n_ref)
        @test all(getproperty(n, field) == getproperty(n_ref, field) for field ∈ fnames)

        # Test that the storage behavior is `AccumulatingStrategic` if it is not given
        # - EMInp.create_single_node(node_type::Type{CO2Storage}, id, node_data::Dict, case_data::AbstractCaseData, storyline::AbstractStoryline, modeltype::EnergyModel)
        delete!(node_data, "storage_behavior")
        n = EMInp.create_single_node(EMInp.NODE_MAP["CO2Storage"], args...)
        @test typeof(n) == typeof(n_ref)
    end

    @testset "Writing" begin
        # Write the input files of the case and read them again
        case, modeltype = co2_stor_case()
        𝒯 = get_time_struct(case)
        dir = mktempdir()
        casename = "case_stor"
        create_input_files(case, modeltype, dir; casename, profile_threshold = 3)
        case_inp, _ = setup_case(dir, OperationalModel, 𝒯, BaseCase(casename))
        n = only(filter(n -> isa(n, CO2Storage), get_nodes(case_inp)))
        n_ref = get_nodes(case)[2]

        # Test that the node is read with the storage behavior and the values of the case
        @test typeof(n) == typeof(n_ref)
        @test charge(n) == charge(n_ref)
        @test level(n) == level(n_ref)
        @test storage_resource(n) == storage_resource(n_ref)
        @test issetequal(inputs(n), inputs(n_ref))
        @test all(inputs(n, p) == inputs(n_ref, p) for p ∈ inputs(n_ref))
        @test isempty(node_data(n))
    end
end

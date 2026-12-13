using EnergyModelsCO2
using EnergyModelsBase
using EnergyModelsInputs
using EnergyModelsInvestments
using HiGHS
using JuMP
using Test
using TimeStruct

const EMB = EnergyModelsBase
const EMC = EnergyModelsCO2
const EMI = EnergyModelsInvestments
const EMInp = EnergyModelsInputs

include("utils.jl")

@testset "CO2" begin
    @testset "CO2 | CO2Source" begin
        include("test_co2_source.jl")
    end

    @testset "CO2 | CO2Storage" begin
        include("test_co2_storage.jl")
    end

    @testset "CO2 | Retrofit" begin
        include("test_retrofit.jl")
    end

    @testset "CO2 | examples" begin
        include("test_examples.jl")
    end
end

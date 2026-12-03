module EMInpExt

using EnergyModelsBase
using EnergyModelsCO2
using EnergyModelsInputs
using EnergyModelsInputs: AbstractCaseData, NODE_MAP, STORAGEBEHAVIOR_MAP
using EnergyModelsInputs.OrderedCollections: OrderedDict
using TimeStruct

const EMB = EnergyModelsBase
const EMCO2 = EnergyModelsCO2
const EMInp = EnergyModelsInputs

include(joinpath("add_functions", "data.jl"))
include(joinpath("add_functions", "node.jl"))
include(joinpath("create_input_functions", "node.jl"))
include("utils.jl")

function __init__()
    NODE_MAP["CO2Source"] = CO2Source
    NODE_MAP["CO2Storage"] = CO2Storage
    NODE_MAP["RefNetworkNodeRetrofit"] = RefNetworkNodeRetrofit
    NODE_MAP["CCSRetroFit"] = CCSRetroFit
    EMInp.EMISSIONSDATA_MAP["CaptureFlueGas"] = CaptureFlueGas
    STORAGEBEHAVIOR_MAP["AccumulatingStrategic"] = EMCO2.AccumulatingStrategic
end

end

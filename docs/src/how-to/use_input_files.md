# [Use input files](@id how_to-inp)

The nodes of `EnergyModelsCO2` can be read from and written to the YAML and CSV input files of [`EnergyModelsInputs`](https://energymodelsx.github.io/EnergyModelsInputs.jl/stable/).
This is implemented in the package extension `EMInpExt`, which is loaded if both `EnergyModelsCO2` and `EnergyModelsInputs` are loaded.
The extension adds support for all introduced types.
The example *[`ccs_retrofit_input.jl`](https://github.com/EnergyModelsX/EnergyModelsCO2.jl/blob/main/examples/ccs_retrofit_input.jl)* reads the case of the example `ccs_retrofit.jl` from input files.
The fields are described in tables with the columns and kinds explained in the *[introduction to the field reference](@extref EnergyModelsInputs fields-intro)* of `EnergyModelsInputs`.
The YAML snippets on this page show the entries of individual elements within the key `techs` of a case file, including the emission data of a node.

## Index

```@contents
Pages = [
    "use_input_files.md",
]
Depth = 2:2
```

## [`CO2Source`](@id how_to-inp-co2_source)

The individual fields of a [`CO2Source`](@ref) node are described in more detail on its *[nodal page](@ref nodes-co2_source)*.
A `CO2Source` node has the same fields as a *[`RefSource`](@extref EnergyModelsInputs fields-emb-node-RefSource)* node.
The difference is that a `CO2Source` allows for CO₂ as output.

| Field | Parameter | Description |
| :--- | :--- | :--- |
| `type` | `-` | Type of the node given as the name of the composite type, here `CO2Source`. **Kind:** `enum(NODE_MAP)` |
| `capacity` | `cap` | Installed capacity of the node in each operational period. **Kind:** `profile` **Restrictions:** non-negative in all operational periods. |
| `OPEX_variable` | `opex_var` | Variable operating expense per unit of capacity utilization. **Kind:** `profile` |
| `OPEX_fixed` | `opex_fixed` | Fixed operating expense per unit of installed capacity in each strategic period. **Kind:** `profile` **Restrictions:** non-negative in all strategic periods and without variations within a strategic period, that is, no operational, scenario, or representative variations. |
| `output` | `output` | Output resources of the node with their conversion values relative to the capacity utilization. **Kind:** `{id: number}` **Restrictions:** non-negative values. |
| `additional_data` | `data` | Extension data of the node as keys of `EXTDATA_MAP`. The implemented strings are `EmissionsData` and `InvestmentData` (if `EnergyModelsInvestments` is loaded). **Kind:** `[string]` **Restrictions:** at most one emission data type, which must not capture CO₂. **Optional:** an empty array or a missing field results in no extension data. |

```yaml
co2_source:
  type: CO2Source
  capacity: 10
  OPEX_variable: 0
  OPEX_fixed: 0
  output: {CO₂: 1}
```

## [`CO2Storage`](@id how_to-inp-co2_storage)

The individual fields of a [`CO2Storage`](@ref) node are described in more detail on its *[nodal page](@ref nodes-co2_storage)*.
A `CO2Storage` node has a `charge` and a `level` capacity.
The storage parameter types of both capacities must include a capacity.
Hence, [`StorOpexVar`](@extref EnergyModelsBase.StorOpexVar) cannot be used for `charge_parameters_type` and `level_parameters_type`.
The storage behavior and the storage capacities are described in the Section *[Storage element fields](@extref EnergyModelsInputs fields-shared-stor)* of `EnergyModelsInputs`.
A `CO2Storage` node has no output, as the stored CO₂ cannot be withdrawn.

| Field | Parameter | Description |
| :--- | :--- | :--- |
| `type` | `-` | Type of the node given as the name of the composite type, here `CO2Storage`. **Kind:** `enum(NODE_MAP)` |
| `storage_behavior` | `-` | Storage behavior of the node given as the name of the composite type. The implemented strings are [`AccumulatingStrategic`](@ref EnergyModelsCO2.AccumulatingStrategic) and [`AccumulatingEmissions`](@extref EnergyModelsBase.AccumulatingEmissions). **Kind:** `enum(STORAGEBEHAVIOR_MAP)` **Restrictions:** an accumulating storage behavior, as the node has no outflow. **Optional:** `AccumulatingStrategic` is used if the field is not provided. |
| `charge_parameters_type` | `-` | Storage parameter type of the `charge` capacity given as the name of the composite type. The implemented strings are `StorCap`, `StorCapOpex`, `StorCapOpexVar`, and `StorCapOpexFixed`. **Kind:** `enum(STORAGEPARAMETERS_MAP)` |
| `charge_capacity` | `capacity` | Installed charge capacity, that is, the maximum injection rate of CO₂. **Kind:** `profile` **Restrictions:** non-negative in all operational periods. |
| `charge_OPEX_variable` | `opex_var` | Variable operating expense per unit injected into the storage. **Kind:** `profile` **Required for:** `StorCapOpex` and `StorCapOpexVar` as `charge_parameters_type`. |
| `charge_OPEX_fixed` | `opex_fixed` | Fixed operating expense per unit of installed charge capacity in each strategic period. **Kind:** `profile` **Restrictions:** non-negative in all strategic periods and without variations within a strategic period, that is, no operational, scenario, or representative variations. **Required for:** `StorCapOpex` and `StorCapOpexFixed` as `charge_parameters_type`. |
| `level_parameters_type` | `-` | Storage parameter type of the `level` capacity given as the name of the composite type. The implemented strings are `StorCap`, `StorCapOpex`, `StorCapOpexVar`, and `StorCapOpexFixed`. **Kind:** `enum(STORAGEPARAMETERS_MAP)` |
| `level_capacity` | `capacity` | Installed storage capacity, that is, the mass of CO₂ that can be stored. **Kind:** `profile` **Restrictions:** non-negative in all operational periods. |
| `level_OPEX_variable` | `opex_var` | Variable operating expense per unit stored in the storage. **Kind:** `profile` **Required for:** `StorCapOpex` and `StorCapOpexVar` as `level_parameters_type`. |
| `level_OPEX_fixed` | `opex_fixed` | Fixed operating expense per unit of installed storage capacity in each strategic period. **Kind:** `profile` **Restrictions:** non-negative in all strategic periods and without variations within a strategic period, that is, no operational, scenario, or representative variations. **Required for:** `StorCapOpex` and `StorCapOpexFixed` as `level_parameters_type`. |
| `resource_stored` | `stor_res` | Id of the stored resource. **Kind:** `id(resource)` **Restrictions:** a `ResourceEmit` that is included in `input`. |
| `input` | `input` | Input resources of the node with their conversion values relative to the charge capacity utilization. The conversion value of the stored resource is not considered. **Kind:** `{id: number}` **Restrictions:** non-negative values and includes the stored resource. |
| `additional_data` | `data` | Extension data of the node as keys of `EXTDATA_MAP`. The implemented string is `StorageInvestmentData` (if `EnergyModelsInvestments` is loaded). **Kind:** `[string]` **Optional:** an empty array or a missing field results in no extension data. |

```yaml
co2_storage:
  type: CO2Storage
  charge_parameters_type: StorCap
  charge_capacity: 5
  level_parameters_type: StorCap
  level_capacity: 1000
  resource_stored: CO₂
  input: {CO₂: 1}
```

## [CO₂ retrofit nodes](@id how_to-inp-CCS_retrofit)

The individual fields of a [`RefNetworkNodeRetrofit`](@ref) and [`CCSRetroFit`](@ref) node are described in more detail on their *[nodal page](@ref nodes-CCS_retrofit)*.
The *[retrofit node types](@ref lib-pub-node-retrofit)* are used together.
A `RefNetworkNodeRetrofit` node transfers its CO₂ emissions to a CO₂ proxy resource instead of emitting them.
A `CCSRetroFit` node receives the CO₂ proxy resource and either captures or emits the CO₂.
The fields are the same for both node types.

| Field | Parameter | Description |
| :--- | :--- | :--- |
| `type` | `-` | Type of the node given as the name of the composite type, here `RefNetworkNodeRetrofit` or `CCSRetroFit`. **Kind:** `enum(NODE_MAP)` |
| `capacity` | `cap` | Installed capacity of the node in each operational period. **Kind:** `profile` **Restrictions:** non-negative in all operational periods. |
| `OPEX_variable` | `opex_var` | Variable operating expense per unit of capacity utilization, that is, per unit of CO₂ captured for a `CCSRetroFit` node. **Kind:** `profile` |
| `OPEX_fixed` | `opex_fixed` | Fixed operating expense per unit of installed capacity in each strategic period. **Kind:** `profile` **Restrictions:** non-negative in all strategic periods and without variations within a strategic period, that is, no operational, scenario, or representative variations. |
| `input` | `input` | Input resources of the node with their conversion values relative to the capacity utilization. The CO₂ proxy resource is not required for a `CCSRetroFit` node. **Kind:** `{id: number}` **Restrictions:** non-negative values. |
| `output` | `output` | Output resources of the node with their conversion values relative to the capacity utilization. The CO₂ proxy resource is not required for a `RefNetworkNodeRetrofit` node, while the CO₂ resource must be included for a `CCSRetroFit` node. **Kind:** `{id: number}` **Restrictions:** non-negative values. |
| `resource_co2_proxy` | `co2_proxy` | Id of the proxy resource that transfers the CO₂ from the `RefNetworkNodeRetrofit` node to the `CCSRetroFit` node. **Kind:** `id(resource)` |
| `additional_data` | `data` | Extension data of the node as keys of `EXTDATA_MAP`. The implemented strings are `EmissionsData` and `InvestmentData` (if `EnergyModelsInvestments` is loaded). **Kind:** `[string]` **Restrictions:** at most one emission data type. **Optional:** an empty array or a missing field results in no extension data. |

```yaml
reference_plant:
  type: RefNetworkNodeRetrofit
  capacity: 100
  OPEX_variable: 0
  OPEX_fixed: 0
  input: {NG: 1}
  output: {Power: 1}
  resource_co2_proxy: CO₂_proxy
  additional_data: [EmissionsData]
  emissions_type: CaptureEnergyEmissions
  emissions_CO2_capture: 1.0
ccs_unit:
  type: CCSRetroFit
  capacity: 50
  OPEX_variable: 0
  OPEX_fixed: 0
  input: {Power: 0.1}
  output: {CO₂: 1}
  resource_co2_proxy: CO₂_proxy
  additional_data: [EmissionsData]
  emissions_type: CaptureFlueGas
  emissions_CO2_capture: 0.9
```

Both node types require emission data that capture CO₂, that is, one of the [`CaptureData`](@extref EnergyModelsBase lib-pub-mod_data-data-types) types described in the Section *[Emission data](@extref EnergyModelsInputs fields-emb-emdata)* of `EnergyModelsInputs`.
`EnergyModelsCO2` introduces in addition the emission data type [`CaptureFlueGas`](@ref) for a `CCSRetroFit` node.
It captures only the CO₂ proxy resource, but not the energy usage related emissions and the process emissions.
It uses the following fields:

| Field | Parameter | Description |
| :--- | :--- | :--- |
| `emissions_type` | `-` | Type of the emission data given as the name of the composite type, here `CaptureFlueGas`. **Kind:** `enum(EMISSIONSDATA_MAP)` **Restrictions:** at most one emission data type for each node. |
| `emissions_process` | `emissions` | Process emissions per unit of capacity utilization for each emission resource. **Kind:** `{id: profile}` **Optional:** the node has no process emissions if the field is not provided. |
| `emissions_CO2_capture` | `co2_capture` | Fraction of the CO₂ proxy resource that is captured. **Kind:** `number` **Restrictions:** in the range [0, 1]. |

```yaml
ccs_unit:
  # Further fields of the node
  additional_data: [EmissionsData]
  emissions_type: CaptureFlueGas
  emissions_CO2_capture: 0.9
```

## [Use input files for new types](@id how_to-inp-ext)

The extension registers its types in the mappings of `EnergyModelsInputs` in its function `__init__`.
It declares no mappings of its own.
New types of other packages based on the types of `EnergyModelsCO2` require their own extension of `EnergyModelsInputs`, as described in *[Extend to work with other packages](https://energymodelsx.github.io/EnergyModelsInputs.jl/stable/extensions/general/)*:

- A new subtype of [`NetworkNodeWithRetrofit`](@ref) requires its registration in `NODE_MAP` and a method for the function `create_single_node`, as the method of the extension is only implemented for `RefNetworkNodeRetrofit` and `CCSRetroFit`.
  The CO₂ proxy resource is written for all subtypes of `NetworkNodeWithRetrofit` as `resource_co2_proxy` through the function [`co2_proxy`](@ref EnergyModelsCO2.co2_proxy).
- A new accumulating storage behavior for a `CO2Storage` requires its registration in `STORAGEBEHAVIOR_MAP`.
  The method of `create_single_node` for a `CO2Storage` then creates the node with this behavior.
- A new [`CaptureData`](@extref EnergyModelsBase.CaptureData) subtype for a `CCSRetroFit` requires its registration in `EMISSIONSDATA_MAP`.
  A method for the function `create_emission_data` is only required if the type cannot be created from the fields `emissions_process` and `emissions_CO2_capture` through its constructor with two arguments.

The module of the extension is accessible through `Base.get_extension(EnergyModelsCO2, :EMInpExt)` if both packages are loaded.

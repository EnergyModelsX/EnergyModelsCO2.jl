# EnergyModelsCO2

This Julia package implements four new nodes with corresponding JuMP variables and constraints, extending the package [`EnergyModelsBase`](https://energymodelsx.github.io/EnergyModelsBase.jl/) with more detailed representation of technologies within the CO₂ capture, transport, and storage value chain.

It implements the following new technology nodes:

1. a [`Source`](@extref EnergyModelsBase.Source) node [`CO2Source`](@ref),
2. a [`Storage`](@extref EnergyModelsBase.Storage) node [`CO2Storage`](@ref),
3. a [`NetworkNode`](@extref EnergyModelsBase.NetworkNode) [`RefNetworkNodeRetrofit`](@ref) to which CCS can be retrofitted, and
4. a [`NetworkNode`](@extref EnergyModelsBase.NetworkNode) [`CCSRetroFit`](@ref) that corresponds to the unit that captures CCS.

The new introduced node types are also documented on the individual node pages.

## Developed nodes

### [`CO2Source`](@ref)

The main difference from a regular [`RefSource`](@extref EnergyModelsBase.RefSource)-node is that the `CO2Source` allows for the CO₂ instance to be an output

### [`CO2Storage`](@ref)

The main difference from a regular [`Storage`](@extref EnergyModelsBase.Storage)-node is that the `CO2Storage` will not reset the storage level at the beginning of each strategic period, but the level will accumulate across the strategic periods.
This allows for proper accounting for the total stored CO₂.
In addition, it takes the total storage limit into account.

### [`RefNetworkNodeRetrofit`](@ref)

The main difference from a regular [`RefNetworkNode`](@extref EnergyModelsBase.RefNetworkNode)-node is that it does not directly emit CO₂.
Instead, a proxy CO₂ is produced that leaves the node in the output.
It cannot be used as standalone, but instead requires the inclusion of a [`CCSRetroFit`](@ref), either directly coupled, or alternatively _via_ an [`Availability`](@extref EnergyModelsBase.Availability) node.

### [`CCSRetroFit`](@ref)

The `CCSRetroFit`-node has to be coupled with a `RefNetworkNodeRetrofit` node.
In the base case, when the installed capacity is 0, all CO₂ entering the node is emitted.
The CO₂ is captured, if a given capacity is installed.
However, it only captures the proxy CO₂ resource and not process or energy use related emissions.

## Manual outline

```@contents
Pages = [
    "manual/quick-start.md",
    "manual/simple-example.md",
    "manual/NEWS.md",
]
Depth = 1
```

## Description of the nodes

```@contents
Pages = [
    "nodes/source.md",
    "nodes/storage.md",
    "nodes/retrofit.md",
]
Depth = 1
```

## How to guides

```@contents
Pages = [
    "how-to/contribute.md",
    "how-to/incorporate_retrofit.md",
    "how-to/use_input_files.md",
]
Depth = 1
```

## Library outline

```@contents
Pages = [
    "library/public.md",
    "library/internals/types.md",
    "library/internals/methods-fields.md",
    "library/internals/methods-EMB.md",
]
Depth = 1
```

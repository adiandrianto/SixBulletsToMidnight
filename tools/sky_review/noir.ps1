Add-Type -Path "$PSScriptRoot/Noir.cs" -ReferencedAssemblies System.Drawing
[Noir]::Run((Resolve-Path "$PSScriptRoot/../..").Path)

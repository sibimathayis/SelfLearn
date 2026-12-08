<#
.SYNOPSIS
    Deploys the rg-orders-vsps-ae-001 infrastructure (Data Factory, Blob storage, ADLS Gen2)
    from main.bicep using the Az PowerShell module.

.DESCRIPTION
    1. Signs in (if needed) and selects the subscription.
    2. Creates the resource group if it doesn't exist.
    3. Validates the template (Test-AzResourceGroupDeployment).
    4. Shows a What-If preview, then deploys (unless -WhatIfOnly).

    Requirements:
      - PowerShell 7+ (or Windows PowerShell 5.1) with the Az module:  Install-Module Az -Scope CurrentUser
      - Bicep CLI on PATH (Az uses it to compile .bicep):  winget install -e --id Microsoft.Bicep
      - Owner, or Contributor + User Access Administrator, on the resource group
        (the template creates role assignments for the Data Factory managed identity).

.EXAMPLE
    ./deploy.ps1 -WhatIfOnly
    ./deploy.ps1
    ./deploy.ps1 -ResourceGroupName rg-orders-vsps-ae-002 -ParameterFile ./main.parameters.dev.json -Force
#>
[CmdletBinding()]
param(
    [string] $SubscriptionId    = '0a251abb-e398-4708-972a-4134d8cfc69b',
    [string] $ResourceGroupName = 'rg-orders-vsps-ae-001',
    [string] $Location          = 'australiaeast',
    [string] $TemplateFile      = (Join-Path $PSScriptRoot 'main.bicep'),
    [string] $ParameterFile     = (Join-Path $PSScriptRoot 'main.parameters.json'),
    [string] $DeploymentName    = ("adf1-{0:yyyyMMdd-HHmmss}" -f (Get-Date)),
    # Only show the What-If preview; don't deploy.
    [switch] $WhatIfOnly,
    # Deploy without the confirmation prompt after What-If.
    [switch] $Force
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

# --- Prerequisites ---------------------------------------------------------
if (-not (Get-Module -ListAvailable -Name Az.Resources)) {
    throw "Az PowerShell module not found. Run: Install-Module Az -Scope CurrentUser"
}
Import-Module Az.Accounts, Az.Resources | Out-Null

if ($TemplateFile -like '*.bicep' -and -not (Get-Command bicep -ErrorAction SilentlyContinue)) {
    throw "Bicep CLI not found on PATH. Install it: winget install -e --id Microsoft.Bicep"
}

foreach ($f in @($TemplateFile, $ParameterFile)) {
    if (-not (Test-Path $f)) { throw "File not found: $f" }
}

# --- Sign in & subscription ------------------------------------------------
$ctx = Get-AzContext
if (-not $ctx) {
    Write-Host "Signing in to Azure..." -ForegroundColor Cyan
    Connect-AzAccount -Subscription $SubscriptionId | Out-Null
}
if ((Get-AzContext).Subscription.Id -ne $SubscriptionId) {
    Set-AzContext -Subscription $SubscriptionId | Out-Null
}
$ctx = Get-AzContext
Write-Host ("Subscription: {0} ({1})" -f $ctx.Subscription.Name, $ctx.Subscription.Id) -ForegroundColor Cyan

# --- Resource group --------------------------------------------------------
$rg = Get-AzResourceGroup -Name $ResourceGroupName -ErrorAction SilentlyContinue
if (-not $rg) {
    if ($WhatIfOnly) {
        Write-Warning "Resource group '$ResourceGroupName' doesn't exist; What-If needs it. Run without -WhatIfOnly to create it."
        return
    }
    Write-Host "Creating resource group '$ResourceGroupName' in $Location..." -ForegroundColor Cyan
    New-AzResourceGroup -Name $ResourceGroupName -Location $Location | Out-Null
}

$deployArgs = @{
    ResourceGroupName     = $ResourceGroupName
    TemplateFile          = $TemplateFile
    TemplateParameterFile = $ParameterFile
}

# --- Validate --------------------------------------------------------------
Write-Host "Validating template..." -ForegroundColor Cyan
$validation = Test-AzResourceGroupDeployment @deployArgs
if ($validation) {
    $validation | ForEach-Object { Write-Error ("{0}: {1}" -f $_.Code, $_.Message) -ErrorAction Continue }
    throw "Template validation failed."
}
Write-Host "Validation passed." -ForegroundColor Green

# --- What-If ---------------------------------------------------------------
Write-Host "What-If preview:" -ForegroundColor Cyan
Get-AzResourceGroupDeploymentWhatIfResult @deployArgs | Out-Host

if ($WhatIfOnly) { return }

if (-not $Force) {
    $answer = Read-Host "Deploy these changes to '$ResourceGroupName'? (y/N)"
    if ($answer -notmatch '^(y|yes)$') { Write-Host "Cancelled."; return }
}

# --- Deploy ----------------------------------------------------------------
Write-Host "Deploying '$DeploymentName'..." -ForegroundColor Cyan
$result = New-AzResourceGroupDeployment @deployArgs -Name $DeploymentName -Verbose:$false

if ($result.ProvisioningState -ne 'Succeeded') {
    throw "Deployment finished with state: $($result.ProvisioningState)"
}

Write-Host "Deployment succeeded." -ForegroundColor Green
$result.Outputs.GetEnumerator() | ForEach-Object {
    Write-Host ("  {0} = {1}" -f $_.Key, $_.Value.Value)
}

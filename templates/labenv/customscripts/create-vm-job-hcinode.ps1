[CmdletBinding()]
param (
    [Parameter(Mandatory = $true, ValueFromPipelineByPropertyName = $true)]
    [string[]] $ImportModulePath,

    [Parameter(Mandatory = $true, ValueFromPipelineByPropertyName = $true)]
    [string] $LogFileName,

    [Parameter(Mandatory = $true, ValueFromPipelineByPropertyName = $true)]
    [string] $LogContext,

    [Parameter(Mandatory = $true, ValueFromPipelineByPropertyName = $true)]
    [string] $JobParamsJson
)

$ErrorActionPreference = [Management.Automation.ActionPreference]::Stop
$WarningPreference = [Management.Automation.ActionPreference]::Continue
$VerbosePreference = [Management.Automation.ActionPreference]::Continue
$ProgressPreference = [Management.Automation.ActionPreference]::SilentlyContinue

function Get-HciNodeRamSize {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true)]
        [int] $NodeCount,

        [Parameter(Mandatory = $true)]
        [ValidateRange(0, [long]::MaxValue)]
        [long] $AddsDcVMRamBytes,

        [Parameter(Mandatory = $true)]
        [ValidateRange(0, [long]::MaxValue)]
        [long] $WacVMRamBytes
    )

    $totalRamBytes = (Get-VMHost).MemoryCapacity
    $labHostReservedRamBytes = [Math]::Floor($totalRamBytes * 0.06)  # Reserve a few percent of the total RAM for the lab host.

    'TotalRamBytes: {0}' -f $totalRamBytes | Write-ScriptLog
    'LabHostReservedRamBytes: {0}' -f $labHostReservedRamBytes | Write-ScriptLog
    'AddsDcVMRamBytes: {0}' -f $AddsDcVMRamBytes | Write-ScriptLog
    'WacVMRamBytes: {0}' -f $WacVMRamBytes | Write-ScriptLog

    # StartupBytes should be a multiple of 2 MB (2 * 1024 * 1024 bytes).
    return [Math]::Floor((($totalRamBytes - $labHostReservedRamBytes - $AddsDcVMRamBytes - $WacVMRamBytes) / $NodeCount) / 2MB) * 2MB
}

function Get-HciNodeProcessorCount {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true)]
        [int] $NodeCount
    )

    # Heuristic calculation.
    # This calculation keeps the ratio of Hyper-V host logical processors : Total Hyper-V VM processors = 1 : approx. 2.5.
    # Approx. 2.5 = ((Floor((Hyper-V host logical processors / Node count) * 2) * Node count) + ADDDS VM processors + WAC VM processors) / Hyper-V host logical processors
    return [Math]::Floor(((Get-VMHost).LogicalProcessorCount / $NodeCount) * 2)
}

function New-HciNodeVM {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true)]
        [PSCustomObject] $VMConfig,

        [Parameter(Mandatory = $true)]
        [string] $VMFolderPath
    )

    'Create the OS disk.' | Write-ScriptLog
    $params = @{
        Path                    = [System.IO.Path]::Combine($VMFolderPath, $VMConfig.VMName, 'osdisk.vhdx')
        Differencing            = $true
        ParentPath              = $VMConfig.ParentVhdPath
        BlockSizeBytes          = 32MB
        PhysicalSectorSizeBytes = 4KB
    }
    $vmOSDiskVhd = New-VHD @params
    'Create the OS disk has been completed.' | Write-ScriptLog

    'Create the VM.' | Write-ScriptLog
    $params = @{
        Name       = $VMConfig.VMName
        Path       = $VMFolderPath
        VHDPath    = $vmOSDiskVhd.Path
        Generation = 2
    }
    New-VM @params | Out-String | Write-ScriptLog
    'Create the VM has been completed.' | Write-ScriptLog

    'Change the VM''s automatic stop action.' | Write-ScriptLog
    Set-VM -Name $VMConfig.VMName -AutomaticStopAction ShutDown
    'Change the VM''s automatic stop action has been completed.' | Write-ScriptLog

    'Configure the VM''s processor.' | Write-ScriptLog
    Set-VMProcessor -VMName $VMConfig.VMName -Count $VMConfig.ProcessorCount -ExposeVirtualizationExtensions $true
    'Configure the VM''s processor has been completed.' | Write-ScriptLog

    'Configure the VM''s memory.' | Write-ScriptLog
    $params = @{
        VMName               = $VMConfig.VMName
        StartupBytes         = $VMConfig.RamBytes
        DynamicMemoryEnabled = $false
    }
    Set-VMMemory @params
    'Configure the VM''s memory has been completed.' | Write-ScriptLog

    'Enable the VM''s vTPM.' | Write-ScriptLog
    $params = @{
        VMName               = $VMConfig.VMName
        NewLocalKeyProtector = $true
        Passthru             = $true
        ErrorAction          = [Management.Automation.ActionPreference]::Stop
    }
    try {
        Set-VMKeyProtector @params | Enable-VMTPM
    }
    catch {
        '{0} (ExceptionMessage: {1} | Exception: {2} | FullyQualifiedErrorId: {3} | CategoryInfo: {4} | ErrorDetailsMessage: {5})' -f @(
            'Caught exception on enable vTPM, will retry to enable vTPM.',
            $_.Exception.Message,
            $_.Exception.GetType().FullName,
            $_.FullyQualifiedErrorId,
            $_.CategoryInfo.ToString(),
            $_.ErrorDetails.Message
        ) | Write-ScriptLog -Level Warning

        # Rescue only once by retry.
        Set-VMKeyProtector @params | Enable-VMTPM
    }
    'Enable the VM''s vTPM has been completed.' | Write-ScriptLog

    'Configure the VM''s network adapters.' | Write-ScriptLog
    Get-VMNetworkAdapter -VMName $VMConfig.VMName | Remove-VMNetworkAdapter

    # Management
    'Configure the {0} network adapter.' -f $VMConfig.NetAdapters.Management.Name | Write-ScriptLog
    $paramsForAdd = @{
        VMName       = $VMConfig.VMName
        Name         = $VMConfig.NetAdapters.Management.Name
        SwitchName   = $VMConfig.NetAdapters.Management.VSwitchName
        DeviceNaming = [Microsoft.HyperV.PowerShell.OnOffState]::On
        Passthru     = $true
    }
    $paramsForSet = @{
        MacAddressSpoofing = [Microsoft.HyperV.PowerShell.OnOffState]::On
        AllowTeaming       = [Microsoft.HyperV.PowerShell.OnOffState]::On
        Passthru           = $true
    }
    Add-VMNetworkAdapter @paramsForAdd |
    Set-VMNetworkAdapter @paramsForSet |
    Set-VMNetworkAdapterVlan -Trunk -NativeVlanId 0 -AllowedVlanIdList '1-4094'
    'Configure the {0} network adapter has been completed.' -f $VMConfig.NetAdapters.Management.Name | Write-ScriptLog

    # Compute
    'Configure the {0} network adapter.' -f $VMConfig.NetAdapters.Compute.Name | Write-ScriptLog
    $paramsForAdd = @{
        VMName       = $VMConfig.VMName
        Name         = $VMConfig.NetAdapters.Compute.Name
        SwitchName   = $VMConfig.NetAdapters.Compute.VSwitchName
        DeviceNaming = [Microsoft.HyperV.PowerShell.OnOffState]::On
        Passthru     = $true
    }
    $paramsForSet = @{
        MacAddressSpoofing = [Microsoft.HyperV.PowerShell.OnOffState]::On
        AllowTeaming       = [Microsoft.HyperV.PowerShell.OnOffState]::On
        Passthru           = $true
    }
    Add-VMNetworkAdapter @paramsForAdd |
    Set-VMNetworkAdapter @paramsForSet |
    Set-VMNetworkAdapterVlan -Trunk -NativeVlanId 0 -AllowedVlanIdList '1-4094'
    'Configure the {0} network adapter has been completed.' -f $VMConfig.NetAdapters.Compute.Name | Write-ScriptLog

    # Storage 1
    'Configure the {0} network adapter.' -f $VMConfig.NetAdapters.Storage1.Name | Write-ScriptLog
    $paramsForAdd = @{
        VMName       = $VMConfig.VMName
        Name         = $VMConfig.NetAdapters.Storage1.Name
        SwitchName   = $VMConfig.NetAdapters.Storage1.VSwitchName
        DeviceNaming = [Microsoft.HyperV.PowerShell.OnOffState]::On
        Passthru     = $true
    }
    $paramsForSet = @{
        AllowTeaming = [Microsoft.HyperV.PowerShell.OnOffState]::On
        Passthru     = $true
    }
    Add-VMNetworkAdapter @paramsForAdd |
    Set-VMNetworkAdapter @paramsForSet |
    Set-VMNetworkAdapterVlan -Trunk -NativeVlanId 0 -AllowedVlanIdList '1-4094'
    'Configure the {0} network adapter has been completed.' -f $VMConfig.NetAdapters.Storage1.Name | Write-ScriptLog

    # Storage 2
    'Configure the {0} network adapter.' -f $VMConfig.NetAdapters.Storage2.Name | Write-ScriptLog
    $paramsForAdd = @{
        VMName       = $VMConfig.VMName
        Name         = $VMConfig.NetAdapters.Storage2.Name
        SwitchName   = $VMConfig.NetAdapters.Storage2.VSwitchName
        DeviceNaming = [Microsoft.HyperV.PowerShell.OnOffState]::On
        Passthru     = $true
    }
    $paramsForSet = @{
        AllowTeaming = [Microsoft.HyperV.PowerShell.OnOffState]::On
        Passthru     = $true
    }
    Add-VMNetworkAdapter @paramsForAdd |
    Set-VMNetworkAdapter @paramsForSet |
    Set-VMNetworkAdapterVlan -Trunk -NativeVlanId 0 -AllowedVlanIdList '1-4094'
    'Configure the {0} network adapter has been completed.' -f $VMConfig.NetAdapters.Storage2.Name | Write-ScriptLog

    'Create the data disks.' | Write-ScriptLog
    $addDataDisksResult = for ($diskIndex = 1; $diskIndex -le $VMConfig.DataDisk.Count; $diskIndex++) {
        $params = @{
            Path                    = [IO.Path]::Combine($VMFolderPath, $VMConfig.VMName, ('datadisk{0}.vhdx' -f $diskIndex))
            Dynamic                 = $true
            SizeBytes               = $VMConfig.DataDisk.SizeBytes
            BlockSizeBytes          = 32MB
            PhysicalSectorSizeBytes = 4KB
            LogicalSectorSizeBytes  = 4KB
        }
        $vmDataDiskVhd = New-VHD @params
        Add-VMHardDiskDrive -VMName $VMConfig.VMName -Path $vmDataDiskVhd.Path -Passthru
    }
    $addDataDisksResult | Format-Table -Property @(
        'VMName',
        'ControllerType',
        'ControllerNumber',
        'ControllerLocation',
        'DiskNumber',
        'Path'
    ) | Out-String -Width 200 | Write-ScriptLog
    'Create the data disks has been completed.' | Write-ScriptLog

    return [PSCustomObject] @{
        OSDiskVhdFilePath = $vmOSDiskVhd.Path
    }
}

function Get-WindowsFeatureToInstall {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true)]
        [string] $HciNodeOperatingSystemSku
    )

    # Azure Local do not need to install any features before Azure Local instance deployment.
    if ([HciLab.OSSku]::AzureStackHciSkus -contains $HciNodeOperatingSystemSku) {
        return ,@()
    }

    $featureNames = @(
        'Microsoft-Hyper-V',                        # Hyper-V, Note: https://twitter.com/pronichkin/status/1294308601276719104
        'FailoverCluster-FullServer',               # Failover-Clustering
        'DataCenterBridging',                       # Data-Center-Bridging
        'Microsoft-Hyper-V-Management-PowerShell',  # Hyper-V-PowerShell
        'ActiveDirectory-PowerShell',               # RSAT-AD-PowerShell
        'ServerManager-Core-RSAT-Feature-Tools',    # RSAT-Feature-Tools
        'FailoverCluster-AdminPak',                 # RSAT-Clustering
        'FailoverCluster-PowerShell'                # RSAT-Clustering-PowerShell, this is need for administration from Cluster Manager in Windows Admin Center.
    )

    return $featureNames
}

function Wait-VMTaskWithReboot {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true)]
        [string] $VMName,

        [Parameter(Mandatory = $true)]
        [TimeSpan] $WaitDuration,

        [Parameter(Mandatory = $true)]
        [ValidateRange(0, 3600)]
        [int] $AttemptIntervalSeconds
    )

    'Wait {0} for the task with reboot within the VM "{1}".' -f $WaitDuration.TOString('hh\:mm\:ss'), $VMName | Write-ScriptLog
    Start-Sleep -Seconds $WaitDuration.TotalSeconds

    while ($true) {
        # The current uptime less than the wait duration indicates that the VM has rebooted.
        $currentUptime = (Get-VM -Name $VMName).Uptime
        'Waiting for reboot on the VM "{0}". Current uptime: {1}' -f $VMName, $currentUptime.ToString('hh\:mm\:ss') | Write-ScriptLog
        if ($currentUptime -lt $WaitDuration) {
            'The VM "{0}" has reboot.' -f $VMName | Write-ScriptLog
            break
        }
        Start-Sleep -Seconds $AttemptIntervalSeconds
    }
}

function Wait-BootstrapServicesReady {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true)]
        [string] $VMName,

        [Parameter(Mandatory = $true)]
        [PSCredential] $Credential,

        [Parameter(Mandatory = $false)]
        [TimeSpan] $AttemptDuration = (New-TimeSpan -Minutes 5),

        [Parameter(Mandatory = $false)]
        [ValidateRange(0, 3600)]
        [int] $AttemptIntervalSeconds = 10
    )

    $attemptStartTime = Get-Date
    while ($true) {
        try {
            'Check the Bootstrap services availability on the VM "{0}".' -f $VMName | Write-ScriptLog
            $params = @{
                VMName      = $VMName
                Credential  = $Credential
                ScriptBlock = {
                    [PSCustomObject] @{
                        'BootstrapManagementService' = (Get-Service -Name 'BootstrapManagementService').Status.ToString()
                        'BootstrapRestService'       = (Get-Service -Name 'BootstrapRestService').Status.ToString()
                    }
                }
                ErrorAction = [Management.Automation.ActionPreference]::Stop
            }
            $result = Invoke-Command @params
            'BootstrapManagementService: {0}, BootstrapRestService: {1}.' -f $result.BootstrapManagementService, $result.BootstrapRestService | Write-ScriptLog
            if (($result.BootstrapManagementService -eq 'Running') -and ($result.BootstrapRestService -eq 'Running')) {
                'The Bootstrap services are ready on the VM "{0}".' -f $VMName | Write-ScriptLog
                break
            }
        }
        catch {
            '{0} (ExceptionMessage: {1} | Exception: {2} | FullyQualifiedErrorId: {3} | CategoryInfo: {4} | ErrorDetailsMessage: {5})' -f @(
                'Checking the Bootstrap services availability...',
                $_.Exception.Message,
                $_.Exception.GetType().FullName,
                $_.FullyQualifiedErrorId,
                $_.CategoryInfo.ToString(),
                $_.ErrorDetails.Message
            ) | Write-ScriptLog -Level Warning
        }
        Start-Sleep -Seconds $AttemptIntervalSeconds

        if ((Get-Date) -gt ($attemptStartTime + $AttemptDuration)) {
            $exceptionMessage = 'The Bootstrap services did not enter the running state in acceptable time ({0}).' -f $AttemptDuration.ToString('hh\:mm\:ss')
            $exceptionMessage | Write-ScriptLog -Level Error
            throw $exceptionMessage
        }
    }
}

function Wait-ManagementServiceConnectivityReady {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true)]
        [string] $VMIPAddress,

        [Parameter(Mandatory = $false)]
        [TimeSpan] $AttemptDuration = (New-TimeSpan -Minutes 5),

        [Parameter(Mandatory = $false)]
        [ValidateRange(0, 3600)]
        [int] $AttemptIntervalSeconds = 10
    )

    $MANAGEMENT_SERVICE_LISTEN_PORT = 9099
    $CONNECTION_TIMEOUT_MS = 2000

    $attemptStartTime = Get-Date
    while ($true) {
        try {
            'Check the Microsoft.Azure.Edge.Bootstrap.ManagementService connectivity on the "{0}".' -f $VMIPAddress | Write-ScriptLog
            $tcpClient = [System.Net.Sockets.TcpClient]::new()
            try {
                $isConnected = $tcpClient.ConnectAsync($VMIPAddress, $MANAGEMENT_SERVICE_LISTEN_PORT).Wait($CONNECTION_TIMEOUT_MS)
                $resultText = if ($isConnected) { 'Connected' } else { 'Not connected' }
                'Microsoft.Azure.Edge.Bootstrap.ManagementService: {0}' -f $resultText | Write-ScriptLog
                if ($isConnected) {
                    break
                }
            }
            finally {
                $tcpClient.Dispose()
            }
        }
        catch {
            '{0} (ExceptionMessage: {1} | Exception: {2} | FullyQualifiedErrorId: {3} | CategoryInfo: {4} | ErrorDetailsMessage: {5})' -f @(
                'Checking the Microsoft.Azure.Edge.Bootstrap.ManagementService connectivity...',
                $_.Exception.Message,
                $_.Exception.GetType().FullName,
                $_.FullyQualifiedErrorId,
                $_.CategoryInfo.ToString(),
                $_.ErrorDetails.Message
            ) | Write-ScriptLog -Level Warning
        }
        Start-Sleep -Seconds $AttemptIntervalSeconds

        if ((Get-Date) -gt ($attemptStartTime + $AttemptDuration)) {
            $exceptionMessage = 'Could not connect to the Microsoft.Azure.Edge.Bootstrap.ManagementService within acceptable time ({0}).' -f $AttemptDuration.ToString('hh\:mm\:ss')
            $exceptionMessage | Write-ScriptLog -Level Error
            throw $exceptionMessage
        }
    }
}

function Invoke-AzureLocalScheduledTask {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true)]
        [string] $VMName,

        [Parameter(Mandatory = $true)]
        [PSCredential] $Credential
    )

    $params = @{
        VMName      = $VMName
        Credential  = $Credential
        ScriptBlock = {
            $task = Get-ScheduledTask -TaskName 'ImageCustomizationScheduledTask'
            if ($task.State -eq 'Ready') {
                $task | Start-ScheduledTask
            }
        }
        ErrorAction = [Management.Automation.ActionPreference]::Stop
    }
    Invoke-Command @params
}

function Wait-AzureLocalScheduledTaskCompletion {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true)]
        [string] $VMName,

        [Parameter(Mandatory = $true)]
        [PSCredential] $Credential,

        [Parameter(Mandatory = $false)]
        [ValidateRange(0, 3600)]
        [int] $RetryTimeoutSeconds = 600,

        [Parameter(Mandatory = $false)]
        [ValidateRange(0, 3600)]
        [int] $RetryIntervalSeconds = 10,

        [Parameter(Mandatory = $false)]
        [ValidateRange(0, 3600)]
        [int] $LoggingIntervalSeconds = 60
    )

    # NOTE: The ImageCustomizationScheduledTask task will disabled after the task has been completed.
    $startTime = Get-Date
    $endTime = $startTime.AddSeconds($RetryTimeoutSeconds)
    while ((Get-Date) -lt $endTime) {
        try {
            $params = @{
                VMName      = $VMName
                Credential  = $Credential
                ScriptBlock = {
                    $task = Get-ScheduledTask -TaskName 'ImageCustomizationScheduledTask'
                    $task.State -eq 'Disabled'
                }
                ErrorAction = [Management.Automation.ActionPreference]::Stop
            }
            if ((Invoke-Command @params)) {
                'The ImageCustomizationScheduledTask task has been completed.' | Write-ScriptLog
                return
            }
        }
        catch {
            '{0} (ExceptionMessage: {1} | Exception: {2} | FullyQualifiedErrorId: {3} | CategoryInfo: {4} | ErrorDetailsMessage: {5})' -f @(
                'Checking the ImageCustomizationScheduledTask task completion...',
                $_.Exception.Message,
                $_.Exception.GetType().FullName,
                $_.FullyQualifiedErrorId,
                $_.CategoryInfo.ToString(),
                $_.ErrorDetails.Message
            ) | Write-ScriptLog -Level Warning
        }

        Start-Sleep -Seconds $RetryIntervalSeconds
        $elapsedSeconds = [int] ((Get-Date) - $startTime).TotalSeconds
        if (($elapsedSeconds % $LoggingIntervalSeconds) -eq 0) {
            '{0} seconds elapsed.' -f $elapsedSeconds | Write-ScriptLog
        }
    }

    throw 'The ImageCustomizationScheduledTask task did not complete in {0} seconds.' -f $RetryTimeoutSeconds
}

try {
    # Mandatory pre-processing.
    $stopwatch = [System.Diagnostics.Stopwatch]::StartNew()
    Import-Module -Name $ImportModulePath -Force
    $labConfig = Get-LabDeploymentConfig
    Start-ScriptLogging -OutputDirectory $labConfig.labHost.folderPath.log -FileName $LogFileName
    Set-ScriptLogDefaultContext -LogContext $LogContext
    'Lab deployment config: {0}' -f ($labConfig | ConvertTo-Json -Depth 16) | Write-ScriptLog

    # Log the job parameters.
    'Job parameters:' | Write-ScriptLog
    foreach ($key in $PSBoundParameters.Keys) {
        if ($PSBoundParameters[$key].GetType().FullName -eq 'System.String[]') {
            '- {0}: {1}' -f $key, ($PSBoundParameters[$key] -join ',') | Write-ScriptLog
        }
        else {
            '- {0}: {1}' -f $key, $PSBoundParameters[$key] | Write-ScriptLog
        }
    }

    # Retrieve the job parameters from the JSON string.
    $jobParams = $JobParamsJson | ConvertFrom-Json

    # Retrieve the admin password from the Key Vault.
    $adminPassword = Get-Secret -KeyVaultName $labConfig.keyVault.name -SecretName $labConfig.keyVault.secretName.adminPassword

    # Hyper-V VM configuration.
    $labNodeConfig = $labConfig.hciNode
    $vmConfig = [PSCustomObject] @{
        VMName         = Format-HciNodeName -Format $labNodeConfig.vmName -Offset $labNodeConfig.vmNameOffset -Index $jobParams.NodeIndex
        ProcessorCount = Get-HciNodeProcessorCount -NodeCount $labNodeConfig.nodeCount
        RamBytes       = Get-HciNodeRamSize -NodeCount $labNodeConfig.nodeCount -AddsDcVMRamBytes $labConfig.addsDC.maximumRamBytes -WacVMRamBytes $labConfig.wac.maximumRamBytes
        ParentVhdPath  = $jobParams.BaseVhdFilePath
        DataDisk       = [PSCustomObject] @{
            Count     = 8
            SizeBytes = $labNodeConfig.dataDiskSizeBytes
        }
        OS = [PSCustomObject] @{
            Sku        = $labNodeConfig.operatingSystem.sku
            ImageIndex = $labNodeConfig.operatingSystem.imageIndex
            Language   = $labConfig.guestOS.culture
            TimeZone   = $labConfig.guestOS.timeZone
        }
        NetAdapters = [PSCustomObject] @{
            Management = [PSCustomObject] @{
                Name               = $labNodeConfig.netAdapters.management.name
                VSwitchName        = $labConfig.labHost.vSwitch.nat.name
                IPAddress          = $labNodeConfig.netAdapters.management.ipAddress -f ($labNodeConfig.ipAddressOffset + $jobParams.NodeIndex)
                PrefixLength       = $labNodeConfig.netAdapters.management.prefixLength
                DefaultGateway     = $labNodeConfig.netAdapters.management.defaultGateway
                DnsServerAddresses = $labNodeConfig.netAdapters.management.dnsServerAddresses
            }
            Compute = [PSCustomObject] @{
                Name         = $labNodeConfig.netAdapters.compute.name
                VSwitchName  = $labConfig.labHost.vSwitch.nat.name
                IPAddress    = $labNodeConfig.netAdapters.compute.ipAddress -f ($labNodeConfig.ipAddressOffset + $jobParams.NodeIndex)
                PrefixLength = $labNodeConfig.netAdapters.compute.prefixLength
            }
            Storage1 = [PSCustomObject] @{
                Name         = $labNodeConfig.netAdapters.storage1.name
                VSwitchName  = $labConfig.labHost.vSwitch.nat.name
                IPAddress    = $labNodeConfig.netAdapters.storage1.ipAddress -f ($labNodeConfig.ipAddressOffset + $jobParams.NodeIndex)
                PrefixLength = $labNodeConfig.netAdapters.storage1.prefixLength
                VlanId       = $labNodeConfig.netAdapters.storage1.vlanId
            }
            Storage2 = [PSCustomObject] @{
                Name         = $labNodeConfig.netAdapters.storage2.name
                VSwitchName  = $labConfig.labHost.vSwitch.nat.name
                IPAddress    = $labNodeConfig.netAdapters.storage2.ipAddress -f ($labNodeConfig.ipAddressOffset + $jobParams.NodeIndex)
                PrefixLength = $labNodeConfig.netAdapters.storage2.prefixLength
                VlanId       = $labNodeConfig.netAdapters.storage2.vlanId
            }
        }
    }
    'Hyper-V VM config: {0}' -f ($vmConfig | ConvertTo-Json -Depth 16) | Write-ScriptLog

    #
    # Hyper-V VM creation
    #

    # Create a new Hyper-V VM.
    $hvVMInfo = New-HciNodeVM -VMConfig $vmConfig -VMFolderPath $labConfig.labHost.folderPath.vm

    # Add Windows features and an unattend file to the VHD.
    $params = @{
        VHDFilePath       = $hvVMInfo.OSDiskVhdFilePath
        ComputerName      = $vmConfig.VMName
        AdminPassword     = $adminPassword
        Language          = $vmConfig.OS.Language
        TimeZone          = $vmConfig.OS.TimeZone
        FeatureName       = Get-WindowsFeatureToInstall -HciNodeOperatingSystemSku $vmConfig.OS.Sku
        LogFolderPath     = $labConfig.labHost.folderPath.log
        LogFileNamePrefix = $LogFileName
    }
    Invoke-VHDSpecialization @params

    # Credentials
    $localAdminCredential = New-LogonCredential -DomainFqdn '.' -Password $adminPassword
    $domainAdminCredential = New-LogonCredential -DomainFqdn $labConfig.addsDomain.fqdn -Password $adminPassword

    'Start the VM "{0}".' -f $vmConfig.VMName | Write-ScriptLog
    Start-VMWithRety -VMName $vmConfig.VMName
    'Start the VM "{0}" has been completed.' -f $vmConfig.VMName | Write-ScriptLog

    if ($labNodeConfig.isAzureLocalDeployment) {
        'Wait time for the 1st initial startup task.' | Write-ScriptLog
        Wait-VMTaskWithReboot -VMName $vmConfig.VMName -WaitDuration (New-TimeSpan -Minutes 2) -AttemptIntervalSeconds 30

        'Wait time for the 2nd initial startup task.' | Write-ScriptLog
        Wait-VMTaskWithReboot -VMName $vmConfig.VMName -WaitDuration (New-TimeSpan -Minutes 6) -AttemptIntervalSeconds 30
    }
    else {
        'Wait time for the initial startup task.' | Write-ScriptLog
        Wait-InitialStartupTask -WaitDuration (New-TimeSpan -Minutes 4)
    }

    'Wait for the VM "{0}" to be ready.' -f $vmConfig.VMName | Write-ScriptLog
    Wait-VMReady -VMName $vmConfig.VMName -Credential $localAdminCredential
    'The VM "{0}" is ready.' -f $vmConfig.VMName | Write-ScriptLog

    #
    # Guest OS configuration
    #

    'Copy the module files into the VM.' | Write-ScriptLog
    $params = @{
        VMName              = $vmConfig.VMName
        Credential          = $localAdminCredential
        SourceFilePath      = (Get-Module -Name 'common').Path
        DestinationPathInVM = 'C:\Windows\Temp'
    }
    $moduleFilePathsWithinVM = Copy-FileIntoVM @params
    'Copy the module files into the VM has been completed.' | Write-ScriptLog

    # The common parameters for Invoke-CommandWithinVM.
    $invokeWithinVMParams = @{
        VMName           = $vmConfig.VMName
        Credential       = $localAdminCredential
        ImportModuleInVM = $moduleFilePathsWithinVM
    }

    # If the HCI node OS is Windows Server with Desktop Experience.
    $wsOS = @(
        [HciLab.OSSku]::WindowsServer2022,
        [HciLab.OSSku]::WindowsServer2025
    )
    if (($vmConfig.OS.ImageIndex -eq [HciLab.OSImageIndex]::WSDatacenterDesktopExperience) -and ($vmConfig.OS.Sku -in $wsOS)) {
        'Configure registry values within the VM.' | Write-ScriptLog
        Invoke-CommandWithinVM @invokeWithinVMParams -ScriptBlock {
            'Disable diagnostics data send screen.' | Write-ScriptLog
            New-RegistryKey -ParentPath 'HKLM:\SOFTWARE\Policies\Microsoft\Windows' -KeyName 'OOBE'
            Set-ItemProperty -Path 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\OOBE' -Name 'DisablePrivacyExperience' -Value 1
            'Disable diagnostics data send screen has been completed.' | Write-ScriptLog

            'Stop Server Manager launch at logon.' | Write-ScriptLog
            Set-ItemProperty -Path 'HKLM:\SOFTWARE\Microsoft\ServerManager' -Name 'DoNotOpenServerManagerAtLogon' -Value 1
            'Stop Server Manager launch at logon has been completed.' | Write-ScriptLog

            'Stop Windows Admin Center popup at Server Manager launch.' | Write-ScriptLog
            Set-ItemProperty -Path 'HKLM:\SOFTWARE\Microsoft\ServerManager' -Name 'DoNotPopWACConsoleAtSMLaunch' -Value 1
            'Stop Windows Admin Center popup at Server Manager launch has been completed.' | Write-ScriptLog

            'Hide the Network Location wizard. All networks will be Public.' | Write-ScriptLog
            New-RegistryKey -ParentPath 'HKLM:\SYSTEM\CurrentControlSet\Control\Network' -KeyName 'NewNetworkWindowOff'
            'Hide the Network Location wizard has been completed.' | Write-ScriptLog

            'Hide the first run experience of Microsoft Edge.' | Write-ScriptLog
            New-RegistryKey -ParentPath 'HKLM:\SOFTWARE\Policies\Microsoft' -KeyName 'Edge'
            Set-ItemProperty -Path 'HKLM:\SOFTWARE\Policies\Microsoft\Edge' -Name 'HideFirstRunExperience' -Value 1
            'Hide the first run experience of Microsoft Edge has been completed.' | Write-ScriptLog
        }
        'Configure registry values within the VM has been completed.' | Write-ScriptLog
    }

    'Rename the network adapters.' | Write-ScriptLog
    Invoke-CommandWithinVM @invokeWithinVMParams -WithRetry -ScriptBlock {
        Get-NetAdapterAdvancedProperty -RegistryKeyword 'HyperVNetworkAdapterName' | ForEach-Object -Process {
            Rename-NetAdapter -Name $_.Name -NewName $_.DisplayValue
        }
    }
    'Rename the network adapters has been completed.' | Write-ScriptLog

    # Management
    $netAdapterConfig = $vmConfig.NetAdapters.Management
    'Configure the IP & DNS on the "{0}" network adapter.' -f $netAdapterConfig.Name | Write-ScriptLog
    Invoke-CommandWithinVM @invokeWithinVMParams -WithRetry -ScriptBlockParamList $netAdapterConfig -ScriptBlock {
        param (
            [Parameter(Mandatory = $true)]
            [PSCustomObject] $NetAdapterConfig
        )

        # Remove default route.
        Get-NetAdapter -Name $NetAdapterConfig.Name |
        Get-NetIPInterface -AddressFamily 'IPv4' |
        Remove-NetRoute -DestinationPrefix '0.0.0.0/0' -Confirm:$false -ErrorAction SilentlyContinue

        # Remove existing NetIPAddresses.
        Get-NetAdapter -Name $NetAdapterConfig.Name |
        Get-NetIPInterface -AddressFamily 'IPv4' |
        Remove-NetIPAddress -Confirm:$false -ErrorAction SilentlyContinue

        # Configure the IP & DNS on the network adapter.
        $paramsForSetNetIPInterface = @{
            AddressFamily = 'IPv4'
            Dhcp          = 'Disabled'
            PassThru      = $true
        }
        $paramsForNewIPAddress = @{
            AddressFamily  = 'IPv4'
            IPAddress      = $NetAdapterConfig.IPAddress
            PrefixLength   = $NetAdapterConfig.PrefixLength
            DefaultGateway = $NetAdapterConfig.DefaultGateway
        }
        $paramsForSetDnsClientServerAddress = @{
            ServerAddresses = $NetAdapterConfig.DnsServerAddresses
        }
        Get-NetAdapter -Name $NetAdapterConfig.Name |
        Set-NetIPInterface @paramsForSetNetIPInterface |
        New-NetIPAddress @paramsForNewIPAddress |
        Set-DnsClientServerAddress @paramsForSetDnsClientServerAddress |
        Out-Null
    }
    'Configure the IP & DNS on the "{0}" network adapter has been completed.' -f $netAdapterConfig.Name | Write-ScriptLog

    # Compute
    $netAdapterConfig = $vmConfig.NetAdapters.Compute
    'Configure the IP & DNS on the "{0}" network adapter.' -f $netAdapterConfig.Name | Write-ScriptLog
    Invoke-CommandWithinVM @invokeWithinVMParams -WithRetry -ScriptBlockParamList $netAdapterConfig -ScriptBlock {
        param (
            [Parameter(Mandatory = $true)]
            [PSCustomObject] $NetAdapterConfig
        )

        # Remove existing NetIPAddresses.
        Get-NetAdapter -Name $NetAdapterConfig.Name |
        Get-NetIPInterface -AddressFamily 'IPv4' |
        Remove-NetIPAddress -Confirm:$false -ErrorAction SilentlyContinue

        # Configure the IP & DNS on the network adapter.
        $paramsForSetNetIPInterface = @{
            AddressFamily = 'IPv4'
            Dhcp          = 'Disabled'
            PassThru      = $true
        }
        $paramsForNewIPAddress = @{
            AddressFamily  = 'IPv4'
            IPAddress      = $NetAdapterConfig.IPAddress
            PrefixLength   = $NetAdapterConfig.PrefixLength
        }
        Get-NetAdapter -Name $NetAdapterConfig.Name |
        Set-NetIPInterface @paramsForSetNetIPInterface |
        New-NetIPAddress @paramsForNewIPAddress |
        Out-Null
    }
    'Configure the IP & DNS on the "{0}" network adapter has been completed.' -f $netAdapterConfig.Name | Write-ScriptLog

    if ($labNodeConfig.isAzureLocalDeployment) {
        # NOTE: The storage network configuration is not needed for Azure Local deployment. It will configure during the Azure Local deployment process.
        'Skip the storage network configuration because the deployment is Azure Local deployment.' | Write-ScriptLog
    }
    else {
        # Storage 1
        $netAdapterConfig = $vmConfig.NetAdapters.Storage1
        'Configure the IP & DNS on the "{0}" network adapter.' -f $netAdapterConfig.Name | Write-ScriptLog
        Invoke-CommandWithinVM @invokeWithinVMParams -WithRetry -ScriptBlockParamList $netAdapterConfig -ScriptBlock {
            param (
                [Parameter(Mandatory = $true)]
                [PSCustomObject] $NetAdapterConfig
            )

            # Remove existing NetIPAddresses.
            Get-NetAdapter -Name $NetAdapterConfig.Name |
            Get-NetIPInterface -AddressFamily 'IPv4' |
            Remove-NetIPAddress -Confirm:$false -ErrorAction SilentlyContinue

            # Configure the IP, DNS and VLAN on the network adapter.
            $paramsForSetNetAdapter = @{
                VlanID   = $NetAdapterConfig.VlanId
                Confirm  = $false
                PassThru = $true
            }
            $paramsForSetNetIPInterface = @{
                AddressFamily = 'IPv4'
                Dhcp          = 'Disabled'
                PassThru      = $true
            }
            $paramsForNewIPAddress = @{
                AddressFamily = 'IPv4'
                IPAddress     = $NetAdapterConfig.IPAddress
                PrefixLength  = $NetAdapterConfig.PrefixLength
            }
            Get-NetAdapter -Name $NetAdapterConfig.Name |
            Set-NetAdapter @paramsForSetNetAdapter |
            Set-NetIPInterface @paramsForSetNetIPInterface |
            New-NetIPAddress @paramsForNewIPAddress |
            Out-Null
        }
        'Configure the IP & DNS on the "{0}" network adapter has been completed.' -f $netAdapterConfig.Name | Write-ScriptLog

        # Storage 2
        $netAdapterConfig = $vmConfig.NetAdapters.Storage2
        'Configure the IP & DNS on the "{0}" network adapter.' -f $netAdapterConfig.Name | Write-ScriptLog
        Invoke-CommandWithinVM @invokeWithinVMParams -WithRetry -ScriptBlockParamList $netAdapterConfig -ScriptBlock {
            param (
                [Parameter(Mandatory = $true)]
                [PSCustomObject] $NetAdapterConfig
            )

            # Remove existing NetIPAddresses.
            Get-NetAdapter -Name $NetAdapterConfig.Name |
            Get-NetIPInterface -AddressFamily 'IPv4' |
            Remove-NetIPAddress -Confirm:$false -ErrorAction SilentlyContinue

            # Configure the IP, DNS and VLAN on the network adapter.
            $paramsForSetNetAdapter = @{
                VlanID   = $NetAdapterConfig.VlanId
                Confirm  = $false
                PassThru = $true
            }
            $paramsForSetNetIPInterface = @{
                AddressFamily = 'IPv4'
                Dhcp          = 'Disabled'
                PassThru      = $true
            }
            $paramsForNewIPAddress = @{
                AddressFamily = 'IPv4'
                IPAddress     = $NetAdapterConfig.IPAddress
                PrefixLength  = $NetAdapterConfig.PrefixLength
            }
            Get-NetAdapter -Name $NetAdapterConfig.Name |
            Set-NetAdapter @paramsForSetNetAdapter |
            Set-NetIPInterface @paramsForSetNetIPInterface |
            New-NetIPAddress @paramsForNewIPAddress |
            Out-Null
        }
        'Configure the IP & DNS on the "{0}" network adapter has been completed.' -f $netAdapterConfig.Name | Write-ScriptLog
    }

    'Log the network settings within the VM.' | Write-ScriptLog
    Invoke-CommandWithinVM @invokeWithinVMParams -WithRetry -ScriptBlock {
        'Network adapter configurations:' | Write-ScriptLog
        Get-NetAdapter | Sort-Object -Property 'Name' | Format-Table -Property @(
            'Name',
            'InterfaceIndex',
            'InterfaceAlias',
            'VlanID',
            'Status',
            'MediaConnectionState',
            'MtuSize',
            'LinkSpeed',
            'MacAddress',
            'InterfaceDescription'
        ) | Out-String -Width 200 | Write-ScriptLog

        'Network adapter IP configurations:' | Write-ScriptLog
        Get-NetIPAddress | Sort-Object -Property 'InterfaceAlias' | Format-Table -Property @(
            'InterfaceAlias',
            'InterfaceIndex',
            'AddressFamily',
            'IPAddress',
            'PrefixLength',
            'PrefixOrigin',
            'SuffixOrigin',
            'AddressState',
            'Store'
        ) | Out-String -Width 200 | Write-ScriptLog

        'Network adapter DNS configurations:' | Write-ScriptLog
        Get-DnsClientServerAddress | Sort-Object -Property 'InterfaceAlias' | Format-Table -Property @(
            'InterfaceAlias',
            'InterfaceIndex',
            @{ Label = 'AddressFamily'; Expression = { Switch ($_.AddressFamily) { 2 { 'IPv4' } 23 { 'IPv6' } default { $_.AddressFamily } } } }
            @{ Label = 'DNSServers'; Expression = { $_.ServerAddresses } }
        ) | Out-String -Width 200 | Write-ScriptLog
    }
    'Log the network settings within the VM has been completed.' | Write-ScriptLog

    # We need to wait for the domain controller VM deployment completion before update the NuGet package provider and the PowerShellGet module.
    'Wait for the domain controller VM deployment completion.' | Write-ScriptLog
    Wait-AddsDcDeploymentCompletion
    'The domain controller VM deployment has been completed.' | Write-ScriptLog

    'Wait for the domain controller with DNS capability to be ready.' | Write-ScriptLog
    $params = @{
        AddsDcVMName       = $labConfig.addsDC.vmName
        AddsDcComputerName = $labConfig.addsDC.vmName  # The DC's computer name is the same as the VM name. It's specified in the unattend.xml.
        Credential         = $domainAdminCredential    # Domain Administrator credential
    }
    Wait-DomainControllerServiceReady @params
    'The domain controller with DNS capability is ready.' | Write-ScriptLog

    # NOTE: The package provider installation needs internet connection and name resolution.
    'Install the NuGet package provider within the VM.' | Write-ScriptLog
    Invoke-CommandWithinVM @invokeWithinVMParams -WithRetry -ScriptBlock {
        Install-PackageProvider -Name 'NuGet' -Scope 'AllUsers' -Force -Verbose | Out-String -Width 200 | Write-ScriptLog
        Get-PackageProvider -Name 'NuGet' -ListAvailable -Force | Out-String -Width 200 | Write-ScriptLog
    }
    'Install the NuGet package provider within the VM has been completed.' | Write-ScriptLog

    # NOTE: The PowerShellGet module installation needs internet connection and name resolution.
    'Install the PowerShellGet module within the VM.' | Write-ScriptLog
    Invoke-CommandWithinVM @invokeWithinVMParams -WithRetry -ScriptBlock {
        Install-Module -Name 'PowerShellGet' -Repository 'PSGallery' -Scope 'AllUsers' -Force -Verbose
        Get-Module -Name 'PowerShellGet' -ListAvailable | Out-String -Width 200 | Write-ScriptLog
    }
    'Install the PowerShellGet module within the VM has been completed.' | Write-ScriptLog

    # The following Azure Local versions have the ImageCustomizationScheduledTask task.
    $osVersionsShouldInvokeScheduledTask = @(
        [HciLab.OSSku]::AzureLocal24H2_2509,
        [HciLab.OSSku]::AzureLocal24H2_2508,
        [HciLab.OSSku]::AzureLocal24H2_2507,
        [HciLab.OSSku]::AzureLocal24H2_2506,
        [HciLab.OSSku]::AzureLocal24H2_2505,
        [HciLab.OSSku]::AzureLocal24H2_2504
    )
    if ($labNodeConfig.isAzureLocalDeployment -and $vmConfig.OS.Sku -in $osVersionsShouldInvokeScheduledTask) {
        'Invoke the Azure Local scheduled task.' | Write-ScriptLog
        Invoke-AzureLocalScheduledTask -VMName $vmConfig.VMName -Credential $invokeWithinVMParams.Credential

        'Wait for the Azure Local scheduled task to be completed.' | Write-ScriptLog
        Wait-AzureLocalScheduledTaskCompletion -VMName $vmConfig.VMName -Credential $invokeWithinVMParams.Credential
        'The Azure Local scheduled task is has been completed.' | Write-ScriptLog
    }
    else {
        'Skip the Azure Local scheduled task invocation because {0} does not have the scheduled task.' -f $vmConfig.OS.Sku | Write-ScriptLog
    }

    'Delete the module files within the VM.' | Write-ScriptLog
    $params = @{
        VMName               = $invokeWithinVMParams.VMName
        Credential           = $invokeWithinVMParams.Credential
        FilePathToRemoveInVM = $invokeWithinVMParams.ImportModuleInVM
        ImportModuleInVM     = $invokeWithinVMParams.ImportModuleInVM
    }
    Remove-FileWithinVM @params
    'Delete the module files within the VM has been completed.' | Write-ScriptLog

    # Disable the Time synchronization in the Integration Services.
    # - Use AD DC as the NTP server for member servers are a common practice.
    # - The Azure Local instance deployment validator will check the NTP settings and connectivity to the NTP server.
    #   The check will fail if the source is "VM IC Time Synchronization Provider".
    if ($labNodeConfig.shouldJoinToAddsDomain -or $labNodeConfig.isAzureLocalDeployment) {
        Disable-VMIntegrationService -VMName $vmConfig.VMName -Name 'Time Synchronization' -Passthru | Out-String | Write-ScriptLog
    }

    if ($labNodeConfig.shouldJoinToAddsDomain) {
        'Join the VM to the AD domain.' | Write-ScriptLog
        $params = @{
            VMName                = $vmConfig.VMName
            LocalAdminCredential  = $localAdminCredential
            DomainFqdn            = $labConfig.addsDomain.fqdn
            DomainAdminCredential = $domainAdminCredential
        }
        Add-VMToADDomain @params
        'Join the VM to the AD domain has been completed.' | Write-ScriptLog
    }

    # NOTE: In some cases, the update process may block the stop operation.
    'Stop the VM "{0}".' -f $vmConfig.VMName | Write-ScriptLog
    Stop-VMWithRety -VMName $vmConfig.VMName
    'Stop the VM "{0}" has been completed.' -f $vmConfig.VMName | Write-ScriptLog

    'Start the VM "{0}".' -f $vmConfig.VMName | Write-ScriptLog
    Start-VMWithRety -VMName $vmConfig.VMName
    'Start the VM "{0}" has been completed.' -f $vmConfig.VMName | Write-ScriptLog

    'Wait for the VM "{0}" to be ready.' -f $vmConfig.VMName | Write-ScriptLog
    $params = @{
        VMName     = $vmConfig.VMName
        Credential = if ($labNodeConfig.shouldJoinToAddsDomain) { $domainAdminCredential } else { $localAdminCredential }
    }
    Wait-VMReady @params
    'The VM "{0}" is ready.' -f $vmConfig.VMName | Write-ScriptLog

    if ($labNodeConfig.isAzureLocalDeployment) {
        'Wait for the Bootstrap services to be available.' | Write-ScriptLog
        Wait-BootstrapServicesReady -VMName $vmConfig.VMName -Credential $localAdminCredential
        'The Bootstrap services are available.' | Write-ScriptLog

        'Wait for the Management Service connectivity to be available.' | Write-ScriptLog
        Wait-ManagementServiceConnectivityReady -VMIPAddress $vmConfig.NetAdapters.Management.IPAddress
        'The Management Service connectivity is available.' | Write-ScriptLog
    }

    'This script has been completed all tasks.' | Write-ScriptLog
}
catch {
    $exceptionMessage = New-ExceptionMessage -ErrorRecord $_
    $exceptionMessage | Write-ScriptLog -Level Error
    throw $exceptionMessage
}
finally {
    # Mandatory post-processing.
    $stopWatch.Stop()
    'Script duration: {0}' -f $stopWatch.Elapsed.toString('hh\:mm\:ss') | Write-ScriptLog
    Stop-ScriptLogging
}

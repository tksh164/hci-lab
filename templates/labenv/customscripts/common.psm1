Add-Type -Language CSharp -TypeDefinition @'
using System;

namespace HciLab
{
    public static class OSSku
    {
        // Operating system symbols.
        public const string AzureLocal24H2_2610 = "azloc24h2_2610";
        public const string AzureLocal24H2_2609 = "azloc24h2_2609";
        public const string AzureLocal24H2_2608 = "azloc24h2_2608";
        public const string AzureLocal24H2_2607 = "azloc24h2_2607";
        public const string AzureLocal24H2_2606 = "azloc24h2_2606";
        public const string AzureLocal24H2_2605 = "azloc24h2_2605";
        public const string AzureLocal24H2_2604 = "azloc24h2_2604";
        public const string AzureLocal24H2_2603 = "azloc24h2_2603";
        public const string AzureLocal24H2_2602 = "azloc24h2_2602";
        public const string AzureLocal24H2_2601 = "azloc24h2_2601";
        public const string AzureLocal24H2_2512 = "azloc24h2_2512";
        public const string AzureLocal24H2_2511 = "azloc24h2_2511";
        public const string AzureLocal24H2_2510 = "azloc24h2_2510";
        public const string AzureLocal24H2_2509 = "azloc24h2_2509";
        public const string AzureLocal24H2_2508 = "azloc24h2_2508";
        public const string AzureLocal24H2_2507 = "azloc24h2_2507";
        public const string AzureLocal24H2_2506 = "azloc24h2_2506";
        public const string AzureLocal24H2_2505 = "azloc24h2_2505";
        public const string AzureLocal24H2_2504 = "azloc24h2_2504";
        public const string AzureStackHci23H2   = "ashci23h2";  // Azure Local 23H2 2503
        public const string AzureStackHci22H2   = "ashci22h2";
        public const string AzureStackHci21H2   = "ashci21h2";
        public const string AzureStackHci20H2   = "ashci20h2";
        public const string WindowsServer2025   = "ws2025";
        public const string WindowsServer2022   = "ws2022";

        // Azure Stack HCI's operating system symbols.
        public static string[] AzureStackHciSkus
        {
            get
            {
                return new string[] {
                    AzureLocal24H2_2610,
                    AzureLocal24H2_2609,
                    AzureLocal24H2_2608,
                    AzureLocal24H2_2607,
                    AzureLocal24H2_2606,
                    AzureLocal24H2_2605,
                    AzureLocal24H2_2604,
                    AzureLocal24H2_2603,
                    AzureLocal24H2_2602,
                    AzureLocal24H2_2601,
                    AzureLocal24H2_2512,
                    AzureLocal24H2_2511,
                    AzureLocal24H2_2510,
                    AzureLocal24H2_2509,
                    AzureLocal24H2_2508,
                    AzureLocal24H2_2507,
                    AzureLocal24H2_2506,
                    AzureLocal24H2_2505,
                    AzureLocal24H2_2504,
                    AzureStackHci23H2,
                    AzureStackHci22H2,
                    AzureStackHci21H2,
                    AzureStackHci20H2
                };
            }
        }
    }

    // Operating system's Windows image index.
    public enum OSImageIndex : int
    {
        AzureStackHci                 = 1,
        WSStandardServerCore          = 1,
        WSStandardDesktopExperience   = 2,
        WSDatacenterServerCore        = 3,
        WSDatacenterDesktopExperience = 4,
    }
}
'@

function ConvertFrom-Jsonc {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true)]
        [ValidateScript({ Test-Path -PathType Leaf -LiteralPath $_ })]
        [string] $FilePath
    )

    # Remove single-line and multi-line comments before ConvertFrom-Json.
    return (Get-Content -LiteralPath $FilePath -Raw) -replace '(?m)(?<=^([^"]|"[^"]*")*)//.*','' -replace '(?ms)/\*.*?\*/','' | ConvertFrom-Json
}

function Out-FileUtf8NoBom {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true, ValueFromPipeline = $true)]
        [string] $Content,

        [Parameter(Mandatory = $true)]
        [string] $FilePath
    )

    $utf8Encoding = [System.Text.UTF8Encoding]::new($false, $true)  # No BOM, throw on invalid bytes.
    [System.IO.File]::WriteAllText($FilePath, $Content, $utf8Encoding)
}

function Select-UniquePSObject {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true, ValueFromPipeline = $true)]
        [PSCustomObject[]] $InputObject,

        [Parameter(Mandatory = $true)]
        [string[]] $KeyPropertyName
    )

    begin {
        $hashSet = [System.Collections.Generic.HashSet[string]]::new()
        $uniqueObjects = @()
    }

    process {
        $uniqueObjects += foreach ($obj in $InputObject) {
            $key = ($KeyPropertyName | ForEach-Object { $obj.$_ }) -join '|'
            if ($hashSet.Add($key)) { $obj }
        }
    }

    end {
        return $uniqueObjects
    }
}

function Add-NestedHashtableValue {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true, ValueFromPipeline = $true)]
        [Hashtable] $Hashtable,

        [Parameter(Mandatory = $true)]
        [string[]] $KeySequence,

        [Parameter(Mandatory = $true)]
        [object] $LeafValue
    )

    $ht = $Hashtable
    for ($i = 0; $i -lt $KeySequence.Length; $i++) {
        $key = $KeySequence[$i]

        if ($i -eq ($KeySequence.Length - 1)) {
            $ht.($key) = $LeafValue
        }
        else {
            if ($ht.Keys -notcontains $key) {
                $ht.($key) = @{}
            }
        }
        $ht = $ht.($key)
    }
}

function New-ExceptionMessage {
    param (
        [Parameter(Mandatory = $true)]
        [System.Management.Automation.ErrorRecord] $ErrorRecord,

        [Parameter(Mandatory = $false)]
        [switch] $AsHandled
    )

    $headerText = 'UNHANDLED EXCEPTION'
    $fenceChar = '#'
    $horizontalLineLength = 42

    if ($AsHandled) {
        $headerText = 'Handled Exception'
        $fenceChar = '='
    }

    $ex = $ErrorRecord.Exception
    $builder = [System.Text.StringBuilder]::new()
    [void] $builder.AppendLine('')
    [void] $builder.AppendLine($fenceChar * $horizontalLineLength)
    [void] $builder.AppendLine($headerText)
    [void] $builder.AppendLine('-' * $horizontalLineLength)
    [void] $builder.AppendLine($ex.Message)
    [void] $builder.AppendLine('')
    [void] $builder.AppendLine('Exception             : ' + $ex.GetType().FullName)
    [void] $builder.AppendLine('FullyQualifiedErrorId : ' + $ErrorRecord.FullyQualifiedErrorId)
    [void] $builder.AppendLine('ErrorDetailsMessage   : ' + $ErrorRecord.ErrorDetails.Message)
    [void] $builder.AppendLine('CategoryInfo          : ' + $ErrorRecord.CategoryInfo.ToString())
    [void] $builder.AppendLine('StackTrace            :')
    [void] $builder.AppendLine($ErrorRecord.ScriptStackTrace)

    [void] $builder.AppendLine('')
    [void] $builder.AppendLine('-------- Exception --------')
    [void] $builder.AppendLine('Exception  : ' + $ex.GetType().FullName)
    [void] $builder.AppendLine('Message    : ' + $ex.Message)
    [void] $builder.AppendLine('Source     : ' + $ex.Source)
    [void] $builder.AppendLine('HResult    : ' + $ex.HResult)
    [void] $builder.AppendLine('StackTrace :')
    [void] $builder.AppendLine($ex.StackTrace)

    $depth = 1
    while ($ex.InnerException) {
        $ex = $ex.InnerException
        [void] $builder.AppendLine('')
        [void] $builder.AppendLine('-------- InnerException {0} --------' -f $depth)
        [void] $builder.AppendLine('Exception  : ' + $ex.GetType().FullName)
        [void] $builder.AppendLine('Message    : ' + $ex.Message)
        [void] $builder.AppendLine('Source     : ' + $ex.Source)
        [void] $builder.AppendLine('HResult    : ' + $ex.HResult)
        [void] $builder.AppendLine('StackTrace :')
        [void] $builder.AppendLine($ex.StackTrace)
        $depth++
    }

    [void] $builder.AppendLine($fenceChar * $horizontalLineLength)
    return $builder.ToString()
}

function New-LogFileName {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $false)]
        [string] $FileName
    )

    return '{0:yyyyMMdd-HHmmss}_{1}_{2}.log' -f [DateTime]::Now, $env:ComputerName, $FileName
}

function Start-ScriptLogging {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true)]
        [string] $OutputDirectory,

        # The log file name suffix. The default value is the file name without extension of the caller script.
        [Parameter(Mandatory = $false)]
        [string] $FileName = [System.IO.Path]::GetFileNameWithoutExtension($MyInvocation.ScriptName)
    )

    if (-not (Test-Path -PathType Container -LiteralPath $OutputDirectory)) {
        New-Item -ItemType Directory -Path $OutputDirectory -Force
    }

    $transcriptFileName = New-LogFileName -FileName $FileName
    $transcriptFilePath = [System.IO.Path]::Combine($OutputDirectory, $transcriptFileName)
    Start-Transcript -LiteralPath $transcriptFilePath -Append -IncludeInvocationHeader
}

function Stop-ScriptLogging {
    [CmdletBinding()]
    param ()

    Stop-Transcript
}

# The script log default context.
$script:scriptLogDefaultConext = ''

function Set-ScriptLogDefaultContext {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true)]
        [string] $LogContext
    )

    $script:scriptLogDefaultConext = $LogContext
}

function Write-ScriptLog {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true, Position = 1, ValueFromPipeline = $true)]
        [AllowEmptyString()]
        [string] $Message,

        [Parameter(Mandatory = $false)]
        [ValidateSet('Info', 'Warning', 'Error')]
        [string] $Level = 'Info',

        [Parameter(Mandatory = $false)]
        [string] $LogContext
    )

    $timestamp = '{0:yyyy-MM-dd HH:mm:ss}' -f [DateTime]::Now
    $computerName = $env:ComputerName.ToLower()
    $context = if ($PSBoundParameters.ContainsKey('LogContext')) {
        '[{0}][{1}]' -f $computerName, $LogContext
    }
    elseif (-not [string]::IsNullOrEmpty($script:scriptLogDefaultConext)) {
        '[{0}][{1}]' -f $computerName, $script:scriptLogDefaultConext
    }
    else {
        '[{0}]' -f $computerName
    }
    '{0} {1,-7} {2} {3}' -f $timestamp, $Level.ToUpper(), $context, $Message | Write-Host -ForegroundColor Cyan
}

function Get-LabDeploymentConfig {
    [CmdletBinding()]
    param ()

    $params = @{
        Method  = 'Get'
        Uri     = 'http://169.254.169.254/metadata/instance/compute/userData?api-version=2021-12-13&format=text'
        Headers = @{
            Metadata = 'true'
        }
        UseBasicParsing = $true
    }
    $encodedUserData = Invoke-RestMethod @params
    return [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($encodedUserData)) | ConvertFrom-Json
}

function Get-MaterialInventoryFilePath {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true)]
        [PSCustomObject] $LabConfig
    )

    return [System.IO.Path]::Combine($LabConfig.labHost.folderPath.temp, 'inventory.json')
}

function Get-Secret {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true)]
        [string] $KeyVaultName,

        [Parameter(Mandatory = $true)]
        [string] $SecretName,

        [Parameter(Mandatory = $false)]
        [switch] $AsPlainText
    )

    'Get a secret value of the "{0}" from the "{1}".' -f $SecretName, $KeyVaultName | Write-ScriptLog

    $ATTEMPT_LIMIT = 10
    for ($attempt = 0; $attempt -lt $ATTEMPT_LIMIT; $attempt++) {
        try {
            # Get a token for Key Vault using VM's managed identity via Azure Instance Metadata Service.
            $accessToken = Get-AccessTokenUsingManagedId -Resource 'https%3A%2F%2Fvault.azure.net'

            # Get a secret value from the Key Vault resource.
            $params = @{
                Method  = 'Get'
                Uri     = ('https://{0}.vault.azure.net/secrets/{1}?api-version=2025-07-01' -f $KeyVaultName, $SecretName)
                Headers = @{
                    Authorization = ('Bearer {0}' -f $accessToken)
                }
                #Verbose = $false
            }
            $secretValue = (Invoke-RestMethod @params).value

            if ($AsPlainText) {
                return $secretValue
            }
            return ConvertTo-SecureString -String $secretValue -AsPlainText -Force
        }
        catch [System.Net.WebException] {
            # Handle the "AKV10046: Unable to resolve the key used for signature validation." exception.
            if ($_.ErrorDetails.Message -like '*AKV10046*') {
                ('Will retry get the secret due to unable to retrieve the value of {0} from {1}: {2}' -f $SecretName, $KeyVaultName, $_.ErrorDetails.Message) | Write-ScriptLog -Level Warning
                Start-Sleep -Seconds 1
            }
            # Handle the "The remote server returned an error: (503) Server Unavailable." exception.
            elseif ($_.Exception.Message -like '*(503) Server Unavailable*') {
                ('Will retry get the secret due to unable to retrieve the value of {0} from {1}: {2}' -f $SecretName, $KeyVaultName, $_.Exception.Message) | Write-ScriptLog -Level Warning
                Start-Sleep -Seconds 5
            }
            else {
                throw $_
            }
        }
    }

    throw 'Could not get a secret value from the Key Vault.'
}

function Get-AccessTokenUsingManagedId {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true)]
        [string] $Resource
    )

    $retryLimit = 10
    for ($retryCount = 0; $retryCount -lt $retryLimit; $retryCount++) {
        try {
            # Get a token for Key Vault using VM's managed identity via Azure Instance Metadata Service.
            $params = @{
                Method  = 'Get'
                Uri     = ('http://169.254.169.254/metadata/identity/oauth2/token?api-version=2021-12-13&resource={0}' -f $Resource)
                Headers = @{
                    Metadata = 'true'
                }
                #Verbose = $false
            }
            return (Invoke-RestMethod @params).access_token
        }
        catch {
            # Common error codes when using IMDS to retrieve load balancer information
            # https://learn.microsoft.com/en-us/azure/load-balancer/troubleshoot-load-balancer-imds
            $httpStatusCode = [int]($_.Exception.Response.StatusCode)
            if ($httpStatusCode -eq 429) {
                ('/metadata/identity/oauth2/token: TooManyRequests: {0}' -f $_.ErrorDetails.Message) | Write-ScriptLog -Level Warning
                Start-Sleep -Seconds 1
            }
            else {
                throw $_
            }
        }
    }

    throw 'Could not get an access token from the Azure Instance Metadata Service endpoint.'
}

function Invoke-FileDownload {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true)]
        [string] $SourceUri,

        [Parameter(Mandatory = $true)]
        [ValidateScript({ Test-Path -PathType Container -LiteralPath $_ })]
        [string] $DownloadFolder,
    
        [Parameter(Mandatory = $true)]
        [string] $FileNameToSave,

        [Parameter(Mandatory = $false)]
        [ValidateRange(0, 1000)]
        [int] $MaxRetryCount = 5,

        [Parameter(Mandatory = $false)]
        [ValidateRange(0, 3600)]
        [int] $RetryIntervalSeconds = 10
    )

    $destinationFilePath = [IO.Path]::Combine($DownloadFolder, $FileNameToSave)

    for ($retryCount = 0; $retryCount -lt $MaxRetryCount; $retryCount++) {
        try {
            'Download the file to "{0}" from "{1}".' -f $destinationFilePath, $SourceUri | Write-ScriptLog
            $params = @{
                FilePath     = 'C:\Windows\System32\curl.exe'
                ArgumentList = '--location --silent --fail --continue-at - --output {0} {1}' -f $destinationFilePath, $SourceUri
                PassThru     = $true
                Wait         = $true
                NoNewWindow  = $true
            }
            $proc = Start-Process @params

            if ($proc.ExitCode -ne 0) {
                throw 'The curl command failed with exit code {0} when downloading the file from {1}.' -f $proc.ExitCode, $SourceUri
            }

            # TODO: Compute file hash and verify
            # Get-FileHash -LiteralPath $destinationFilePath -Algorithm SHA256

            return Get-Item -LiteralPath $destinationFilePath
        }
        catch {
            '{0} (ExceptionMessage: {1} | Exception: {2} | FullyQualifiedErrorId: {3} | CategoryInfo: {4} | ErrorDetailsMessage: {5})' -f @(
                'Will retry the download...',
                $_.Exception.Message,
                $_.Exception.GetType().FullName,
                $_.FullyQualifiedErrorId,
                $_.CategoryInfo.ToString(),
                $_.ErrorDetails.Message
            ) | Write-ScriptLog -Level Warning

            if (Test-Path -PathType Leaf -LiteralPath $destinationFilePath) {
                Remove-Item -LiteralPath $destinationFilePath -Force -ErrorAction Continue
            }
        }
        Start-Sleep -Seconds $RetryIntervalSeconds
    }
    throw 'The download from "{0}" did not succeed in the acceptable retry count ({1}).' -f $SourceUri, $MaxRetryCount
}

function New-RegistryKey {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true)]
        [string] $ParentPath,

        [Parameter(Mandatory = $true)]
        [string] $KeyName
    )

    $path = [IO.Path]::Combine($ParentPath, $KeyName)
    if ((Get-Item -LiteralPath $path -ErrorAction SilentlyContinue) -eq $null) {
        'Create a new registry key "{0}" under "{1}"' -f $KeyName, $ParentPath | Write-ScriptLog
        New-Item -ItemType Directory -Path $ParentPath -Name $KeyName | Out-String -Width 200 | Write-ScriptLog
        'Create a new registry key "{0}" under "{1}" completed.' -f $KeyName, $ParentPath | Write-ScriptLog
    }
}

function Format-HciNodeName {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true)]
        [string] $Format,

        [Parameter(Mandatory = $true)]
        [int] $Offset,

        [Parameter(Mandatory = $true)]
        [uint32] $Index
    )

    return $Format -f ($Offset + $Index)
}

function New-UnattendAnswerFileContent
{
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true)]
        [string] $ComputerName,

        [Parameter(Mandatory = $true)]
        [securestring] $Password,

        [Parameter(Mandatory = $true)]
        [string] $Culture,

        [Parameter(Mandatory = $true)]
        [string] $TimeZone
    )

    # Convert an admin password to the unattend file format.
    $encodedAdminPassword = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes(([Runtime.InteropServices.Marshal]::PtrToStringAuto([Runtime.InteropServices.Marshal]::SecureStringToBSTR($Password))) + 'AdministratorPassword'))

    return @'
<?xml version="1.0" encoding="utf-8"?>
<unattend xmlns="urn:schemas-microsoft-com:unattend">
    <servicing></servicing>
    <settings pass="oobeSystem">
        <component name="Microsoft-Windows-Shell-Setup" processorArchitecture="amd64" publicKeyToken="31bf3856ad364e35" language="neutral" versionScope="nonSxS" xmlns:wcm="http://schemas.microsoft.com/WMIConfig/2002/State" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance">
            <UserAccounts>
                <AdministratorPassword>
                    <Value>{0}</Value>
                    <PlainText>false</PlainText>
                </AdministratorPassword>
            </UserAccounts>
            <OOBE>
                <SkipMachineOOBE>true</SkipMachineOOBE>
                <SkipUserOOBE>true</SkipUserOOBE>
            </OOBE>
        </component>
    </settings>
    <settings pass="specialize">
        <component name="Microsoft-Windows-Shell-Setup" processorArchitecture="amd64" publicKeyToken="31bf3856ad364e35" language="neutral" versionScope="nonSxS" xmlns:wcm="http://schemas.microsoft.com/WMIConfig/2002/State" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance">
            <ComputerName>{1}</ComputerName>
            <TimeZone>{2}</TimeZone>
        </component>
        <component name="Microsoft-Windows-International-Core" processorArchitecture="amd64" publicKeyToken="31bf3856ad364e35" language="neutral" versionScope="nonSxS" xmlns:wcm="http://schemas.microsoft.com/WMIConfig/2002/State" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance">
            <InputLocale>{3}</InputLocale>
            <SystemLocale>{3}</SystemLocale>
            <UILanguage>{3}</UILanguage>
            <UserLocale>{3}</UserLocale>
        </component>
        <component name="Microsoft-Windows-TerminalServices-LocalSessionManager" processorArchitecture="amd64" publicKeyToken="31bf3856ad364e35" language="neutral" versionScope="nonSxS" xmlns:wcm="http://schemas.microsoft.com/WMIConfig/2002/State" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance">
            <fDenyTSConnections>false</fDenyTSConnections>
        </component>
        <component name="Networking-MPSSVC-Svc" processorArchitecture="amd64" publicKeyToken="31bf3856ad364e35" language="neutral" versionScope="nonSxS" xmlns:wcm="http://schemas.microsoft.com/WMIConfig/2002/State" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance">
            <FirewallGroups>
                <FirewallGroup wcm:action="add" wcm:keyValue="RemoteDesktop">
                    <Active>true</Active>
                    <Group>@FirewallAPI.dll,-28752</Group>
                    <Profile>domain</Profile>
                </FirewallGroup>
            </FirewallGroups>
        </component>
    </settings>
</unattend>
'@ -f $encodedAdminPassword, $ComputerName, $TimeZone, $Culture
}

function Test-WindowsImageMount {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true)]
        [ValidateScript({ Test-Path -PathType Container -LiteralPath $_ })]
        [string] $VHDMountFolderPath
    )

    $mountFolder = Get-Item -LiteralPath $VHDMountFolderPath
    return [bool] ($mountFolder.Attributes -band [System.IO.FileAttributes]::ReparsePoint)
}

function Wait-VHDDismountCompletion {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true)]
        [ValidateScript({ Test-Path -PathType Container -LiteralPath $_ })]
        [string] $VHDMountFolderPath,

        [Parameter(Mandatory = $true)]
        [string] $LogFilePath
    )

    while ($true) {
        if (-not (Test-WindowsImageMount -VHDMountFolderPath $VHDMountFolderPath)) {
            break
        }
        'Wait for the VHD dismount completion...' | Write-ScriptLog -LogContext $VHDMountFolderPath
        Start-Sleep -Seconds 5
    }

    $mountedImage = Get-WindowsImage -Mounted -LogPath $LogFilePath
    if (($mountedImage | Where-Object -Property 'Path' -EQ -Value $VHDMountFolderPath) -ne $null) {
        $mountedImage | Format-List -Property '*' | Out-String -Width 200 | Write-ScriptLog -Level Error -Context $VHDMountFolderPath
        throw 'The VHD dismount has not completed yet with the mount folder path "{0}".' -f $VHDMountFolderPath
    }
}

function Invoke-VHDSpecialization {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true)]
        [ValidateScript({ Test-Path -PathType Leaf -LiteralPath $_ })]
        [string] $VHDFilePath,

        [Parameter(Mandatory = $true)]
        [string] $ComputerName,

        [Parameter(Mandatory = $true)]
        [securestring] $AdminPassword,

        [Parameter(Mandatory = $true)]
        [string] $Language,

        [Parameter(Mandatory = $true)]
        [string] $TimeZone,

        [Parameter(Mandatory = $true)][AllowEmptyCollection()]
        [string[]] $FeatureName,

        [Parameter(Mandatory = $true)]
        [ValidateScript({ Test-Path -PathType Container -LiteralPath $_ })]
        [string] $LogFolderPath,

        [Parameter(Mandatory = $true)]
        [string] $LogFileNamePrefix
    )

    try {
        $vhdFolderName = [System.IO.Path]::GetFileNameWithoutExtension([System.IO.Path]::GetDirectoryName($VHDFilePath))
        $uniqueString = (New-Guid).Guid.Substring(0, 4)

        # Create a folder to use the mount point of the VHD.
        $vhdMountFolderPath = [System.IO.Path]::Combine('C:\', $vhdFolderName + '-vhd-mount-' + $uniqueString)
        'Create the VHD mount folder "{0}".' -f $vhdMountFolderPath | Write-ScriptLog -LogContext $VHDFilePath
        New-Item -ItemType Directory -Path $vhdMountFolderPath -Force | Out-String | Write-ScriptLog -LogContext $VHDFilePath

        # Create a folder to use the scratch folder.
        $scratchFolderPath = [System.IO.Path]::Combine('C:\', $vhdFolderName + '-vhd-scratch-' + $uniqueString)
        'Create the scratch folder "{0}".' -f $scratchFolderPath | Write-ScriptLog -LogContext $VHDFilePath
        New-Item -ItemType Directory -Path $scratchFolderPath -Force | Out-String | Write-ScriptLog -LogContext $VHDFilePath

        # VHD mount log file path.
        $vhdMountLogFilePath = [System.IO.Path]::Combine($LogFolderPath, (New-LogFileName -FileName ($LogFileNamePrefix + '_vhd-mount')))
        'VHD mount log file path: "{0}"' -f $vhdMountLogFilePath | Write-ScriptLog -LogContext $VHDFilePath

        'Mount the VHD.' | Write-ScriptLog -LogContext $VHDFilePath
        $params = @{
            Path             = $vhdMountFolderPath
            Index            = 1
            ImagePath        = $VHDFilePath
            ScratchDirectory = $scratchFolderPath
            LogPath          = $vhdMountLogFilePath
            LogLevel         = 'WarningsInfo'
        }
        Mount-WindowsImage @params | Out-String | Write-ScriptLog -LogContext $VHDFilePath
        'Mount the VHD has been completed.' | Write-ScriptLog -LogContext $VHDFilePath

        # Create a folder to put the unattend answer file.
        $pantherFolderPath = [System.IO.Path]::Combine($vhdMountFolderPath, 'Windows', 'Panther')
        'Create the Panther folder "{0}".' -f $pantherFolderPath | Write-ScriptLog -LogContext $VHDFilePath
        New-Item -ItemType Directory -Path $pantherFolderPath -Force | Out-String | Write-ScriptLog -LogContext $VHDFilePath

        'Generate the unattend file content.' | Write-ScriptLog -LogContext $VHDFilePath
        $params = @{
            ComputerName = $ComputerName
            Password     = $AdminPassword
            Culture      = $Language
            TimeZone     = $TimeZone
        }
        $unattendFileContent = New-UnattendAnswerFileContent @params
        'Generate the unattend file content has been completed.' | Write-ScriptLog -LogContext $VHDFilePath

        $unattendFilePath = [System.IO.Path]::Combine($pantherFolderPath, 'unattend.xml')
        'Create the unattend answer file "{0}".' -f $unattendFilePath | Write-ScriptLog -LogContext $VHDFilePath
        Set-Content -LiteralPath $unattendFilePath -Value $unattendFileContent -Force
        'Create the unattend answer file has been completed.' | Write-ScriptLog -LogContext $VHDFilePath

        if ($FeatureName.Count -gt 0) {
            # Windows feature log file path.
            $winFeatureLogFilePath = [System.IO.Path]::Combine($LogFolderPath, (New-LogFileName -FileName ($LogFileNamePrefix + '_win-feature')))
            'Windows feature log file path: "{0}"' -f $winFeatureLogFilePath | Write-ScriptLog -LogContext $VHDFilePath

            'Add Windows features.' | Write-ScriptLog -LogContext $VHDFilePath
            $params = @{
                Path             = $vhdMountFolderPath
                FeatureName      = $FeatureName
                All              = $true
                ScratchDirectory = $ScratchFolderPath
                NoRestart        = $true
                LogPath          = $winFeatureLogFilePath
                LogLevel         = 'WarningsInfo'
            }
            Enable-WindowsOptionalFeature @params | Format-List -Property '*' | Out-String | Write-ScriptLog -LogContext $VHDFilePath
            'Add Windows features has been completed.' | Write-ScriptLog -LogContext $VHDFilePath
        }
        else {
            'No Windows feature need to be added.' | Write-ScriptLog -LogContext $VHDFilePath
        }
    }
    finally {
        if (Test-WindowsImageMount -VHDMountFolderPath $vhdMountFolderPath) {
            # VHD dismount log file path.
            $vhdDismountLogFilePath = [System.IO.Path]::Combine($LogFolderPath, (New-LogFileName -FileName ($LogFileNamePrefix + '_vhd-dismount')))
            'VHD dismount log file path: "{0}"' -f $vhdDismountLogFilePath | Write-ScriptLog -LogContext $VHDFilePath

            'Dismount the VHD.' | Write-ScriptLog -LogContext $VHDFilePath
            $params = @{
                Path             = $vhdMountFolderPath
                Save             = $true
                ScratchDirectory = $ScratchFolderPath
                LogPath          = $vhdDismountLogFilePath
                LogLevel         = 'WarningsInfo'
            }
            Dismount-WindowsImage @params | Out-String | Write-ScriptLog -LogContext $VHDFilePath

            # VHD dismount waiting log file path.
            $vhdDismountWaitLogFilePath = [System.IO.Path]::Combine($LogFolderPath, (New-LogFileName -FileName ($LogFileNamePrefix + '_vhd-dismount-wait')))
            'VHD dismount waiting log file path: "{0}"' -f $vhdDismountWaitLogFilePath | Write-ScriptLog -LogContext $VHDFilePath

            'Waiting for dismount of the VHD (MountPath: "{0}").' -f $vhdMountFolderPath | Write-ScriptLog -LogContext $VHDFilePath
            Wait-VHDDismountCompletion -VHDMountFolderPath $vhdMountFolderPath -LogFilePath $vhdDismountWaitLogFilePath
            'Dismount the VHD has been completed.' | Write-ScriptLog -LogContext $VHDFilePath
        }

        if (Test-Path -PathType Container -LiteralPath $vhdMountFolderPath) {
            'Delete the VHD mount folder "{0}".' -f $vhdMountFolderPath | Write-ScriptLog -LogContext $VHDFilePath
            Remove-Item $vhdMountFolderPath -Force
        }

        if (Test-Path -PathType Container -LiteralPath $scratchFolderPath) {
            'Delete the scratch folder "{0}".' -f $scratchFolderPath | Write-ScriptLog -LogContext $VHDFilePath
            Remove-Item $scratchFolderPath -Force
        }
    }
}

function CreateWaitHandleForSerialization {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true)]
        [string] $SyncEventName
    )

    return [System.Threading.EventWaitHandle]::new(
        $true,
        [System.Threading.EventResetMode]::AutoReset,
        $SyncEventName
    )
}

function Start-VMWithRety {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true)]
        [string] $VMName,

        [Parameter(Mandatory = $false)]
        [TimeSpan] $AttemptDuration = (New-TimeSpan -Minutes 5),

        [Parameter(Mandatory = $false)]
        [ValidateRange(0, 3600)]
        [int] $AttemptIntervalSeconds = 5
    )
    
    $attemptStartTime = Get-Date
    while ($true) {
        try {
            'Attempting to start the VM "{0}".' -f $VMName | Write-ScriptLog
            $vm = Start-VM -Name $VMName -Passthru -ErrorAction Stop
            if ($vm -ne $null) {
                'The VM "{0}" is started.' -f $VMName | Write-ScriptLog
                break
            }
        }
        catch {
            # NOTE: In sometimes, we need retry to waiting for unmount the VHD.
            New-ExceptionMessage -ErrorRecord $_ -AsHandled | Write-ScriptLog -Level Warning
            Start-Sleep -Seconds $AttemptIntervalSeconds
        }

        if ((Get-Date) -gt ($attemptStartTime + $AttemptDuration)) {
            $exceptionMessage = 'The VM "{0}" was not start in the acceptable time ({1}).' -f $VMName, $AttemptDuration.ToString('hh\:mm\:ss')
            $exceptionMessage | Write-ScriptLog -Level Error
            throw $exceptionMessage
        }
    }
}

function Wait-VMReady {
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
    :attempt while ($true) {
        if ((Get-Date) -gt ($attemptStartTime + $AttemptDuration)) {
            $exceptionMessage = 'The VM "{0}" did not ready the acceptable time ({1}).' -f $VMName, $AttemptDuration.ToString('hh\:mm\:ss')
            $exceptionMessage | Write-ScriptLog -Level Error
            throw $exceptionMessage
        }

        'Waiting for the VM "{0}" to be ready...' -f $VMName | Write-ScriptLog
        Start-Sleep -Seconds $AttemptIntervalSeconds

        # Check the VM state.
        $vmState = (Get-VM -VMName $VMName).State
        'The VM "{0}" is in the "{1}" state.' -f $VMName, $vmState | Write-ScriptLog
        if ($vmState -eq 'Off') {
            Start-VMWithRety -VMName $VMName
            continue attempt
        }
        if ($vmState -ne 'Running') {
            continue attempt
        }

        # Check the integration services status of the VM.
        $serviceNames = @('Heartbeat', 'Shutdown')
        foreach ($serviceName in $serviceNames) {
            $serviceStatus = (Get-VMIntegrationService -VMName $VMName -Name $serviceName).PrimaryOperationalStatus
            'The {0} service status of the VM "{1}" is "{2}".' -f $serviceName, $VMName, $serviceStatus | Write-ScriptLog
            if ($serviceStatus -ne 'Ok') {
                continue attempt
            }
        }

        # Check the LLMNR name resolution of the VM.
        $result = Resolve-DnsName -Name $VMName -Type A -LlmnrOnly -ErrorAction Ignore -Verbose:$false
        if ($result -eq $null) {
            'The name "{0}" couldn''t resolve by LLMNR.' -f $VMName | Write-ScriptLog
            continue attempt
        }
        # Check the PowerShell Direct availability on the VM.
        try {
            $result = Invoke-Command -VMName $VMName -Credential $Credential -ScriptBlock { 'ready' } -ErrorAction Stop
            'Invoke a command via PowerShell Direct on the VM "{0}" returns "{1}".' -f $VMName, $result | Write-ScriptLog
            if ($result -eq 'ready') {
                break attempt
            }
        }
        catch {
            $er = $_

            # The VM may have restarted while PowerShell Direct was running.
            if (($er.Exception -is [System.Management.Automation.Remoting.PSRemotingTransportException]) -and ($er.Exception.Message -like '*The Hyper-V socket target process has ended.*')) {
                'The VM "{0}" may have restarted while PowerShell Direct was running. Wait for the guest operating system to be ready.' -f $VMName | Write-ScriptLog
            }
            else {
                '{0} (ExceptionMessage: {1} | Exception: {2} | FullyQualifiedErrorId: {3} | CategoryInfo: {4} | ErrorDetailsMessage: {5})' -f @(
                    ('PowerShell Direct is not ready on the VM "{0}".' -f $VMName),
                    $er.Exception.Message,
                    $er.Exception.GetType().FullName,
                    $er.FullyQualifiedErrorId,
                    $er.CategoryInfo.ToString(),
                    $er.ErrorDetails.Message
                ) | Write-ScriptLog
            }
            continue attempt
        }
    }
}

function Stop-VMSurely {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true)]
        [string] $VMName,

        [Parameter(Mandatory = $false)]
        [TimeSpan] $AttemptDuration = (New-TimeSpan -Minutes 5),

        [Parameter(Mandatory = $false)]
        [ValidateRange(0, 3600)]
        [int] $AttemptIntervalSeconds = 5
    )

    'Stop the VM "{0}".' -f $VMName | Write-ScriptLog
    $isStopVMInitiated = $false
    $isGuestOsRebooted = $false
    $attemptStopVMStartTime = Get-Date
    while ((Get-Date) -lt ($attemptStopVMStartTime + $AttemptDuration)) {
        try {
            Stop-VM -Name $VMName
            'Stop the VM "{0}" was initiated.' -f $VMName | Write-ScriptLog
            $isStopVMInitiated = $true
            break
        }
        catch {
            New-ExceptionMessage -ErrorRecord $_ -AsHandled | Write-ScriptLog -Level Warning

            # A system shutdown has already been scheduled.
            if (($_.Exception -is [Microsoft.HyperV.PowerShell.VirtualizationException]) -and ($_.Exception.Message -like '*0x800704a6*')) {
                'A system shutdown has already been scheduled.' -f $VMName | Write-ScriptLog
                $isGuestOsRebooted = $true
                $isStopVMInitiated = $true
                break
            }
        }
        Start-Sleep -Seconds $AttemptIntervalSeconds

        # catch [Microsoft.HyperV.PowerShell.VirtualizationException] {
        #     # A system shutdown has already been scheduled.
        #     if ($_.Exception.Message -like '*0x800704a6*') {
        #         New-ExceptionMessage -ErrorRecord $_ -AsHandled | Write-ScriptLog -Level Warning
        #         Start-Sleep -Seconds $AttemptIntervalSeconds
        #     }
        #     else {
        #         throw $_
        #     }
        # }
    }

    if (-not $isStopVMInitiated) {
        $exceptionMessage = 'Stop the VM "{0}" could not initiated in the acceptable time ({1}).' -f $VMName, $AttemptDuration.ToString('hh\:mm\:ss')
        $exceptionMessage | Write-ScriptLog -Level Error
        throw $exceptionMessage
    }

    # Wait for the VM to turn off.
    $turnOffProbingStartTime = Get-Date
    while ((Get-Date) -lt ($turnOffProbingStartTime + $AttemptDuration)) {
        # Check the VM was turned off.
        $vm = Get-VM -VMName $VMName
        if ($vm.State -eq 'Off') {
            'The VM "{0}" is stopped.' -f $VMName | Write-ScriptLog
            return
        }

        # Check the VM is rebooted if the guest OS is rebooted instead of turning off.
        if ($isGuestOsRebooted) {
            $heartbeatVmis = Get-VMIntegrationService -VMName $VMName -Name 'Heartbeat'
            if ($heartbeatVmis.PrimaryOperationalStatus -ne 'Ok') {
                'The heartbeat service on the VM "{0}" is not available. It seems rebooted.' -f $VMName | Write-ScriptLog
                return
            }
        }

        'The VM "{0}" is "{1}". Wait for the VM "{0}" to stop.' -f $VMName, $vm.State | Write-ScriptLog
        Start-Sleep -Seconds $AttemptIntervalSeconds
    }

    $exceptionMessage = 'The VM "{0}" was not stopped in the acceptable time ({1}).' -f $VMName, $AttemptDuration.ToString('hh\:mm\:ss')
    $exceptionMessage | Write-ScriptLog -Level Error
    throw $exceptionMessage
}

function Wait-PowerShellDirectReady {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true)]
        [string] $VMName,

        [Parameter(Mandatory = $true)]
        [PSCredential] $Credential
    )

    # Wait for the guest operating system to be ready before checking PowerShell Direct readiness.
    Wait-LabVMGuestOperatingSystemReady -VMName $VMName

    $psdCheckTimeoutSeconds = 300
    $psdCheckTimeout = [System.DateTime]::Now.AddSeconds($psdCheckTimeoutSeconds)
    $timeoutRestCount = 0
    while ($true) {
        try {
            'Wait for PowerShell Direct of the VM "{0}".' -f $VMName | Write-ScriptLog
            $result = Invoke-Command -VMName $VMName -Credential $Credential -ScriptBlock { 'ready' } -ErrorAction Stop
            if ($result -eq 'ready') {
                break
            }
        }
        catch {
            $er = $_

            # The VM may have restarted while PowerShell Direct was running.
            if (($er.Exception -is [System.Management.Automation.Remoting.PSRemotingTransportException]) -and ($er.Exception.Message -like '*The Hyper-V socket target process has ended.*')) {
                'The VM "{0}" may have restarted while PowerShell Direct was running. Wait for the guest operating system to be ready.' -f $VMName | Write-ScriptLog
                Wait-LabVMGuestOperatingSystemReady -VMName $VMName
                'Reset the PowerShell Direct checking timeout.' | Write-ScriptLog
                $psdCheckTimeout = [System.DateTime]::Now.AddSeconds($psdCheckTimeoutSeconds)
                $timeoutRestCount++
            }
            else {
                '{0} (ExceptionMessage: {1} | Exception: {2} | FullyQualifiedErrorId: {3} | CategoryInfo: {4} | ErrorDetailsMessage: {5})' -f @(
                    'Probing PowerShell Direct ready state...',
                    $er.Exception.Message,
                    $er.Exception.GetType().FullName,
                    $er.FullyQualifiedErrorId,
                    $er.CategoryInfo.ToString(),
                    $er.ErrorDetails.Message
                ) | Write-ScriptLog -Level Warning
            }
        }

        Start-Sleep -Seconds 10

        if ($timeoutRestCount -gt 2) {
            throw 'PowerShell Direct of the VM "{0}" did not to be ready even reset timeout {1} times.' -f $VMName, $timeoutRestCount
        }

        if ([System.DateTime]::Now -gt $psdCheckTimeout) {
            throw 'PowerShell Direct of the VM "{0}" did not to be ready in {1} seconds.' -f $VMName, $psdCheckTimeoutSeconds
        }
    }
    'PowerShell Direct of the VM "{0}" is ready.' -f $VMName | Write-ScriptLog
}

function Wait-LabVMGuestOperatingSystemReady {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true)]
        [string] $VMName
    )

    # Check the VM's state is in the Running state.
    $vmStateCheckTimeoutSeconds = 60
    $vmStateCheckTimeout = [System.DateTime]::Now.AddSeconds($vmStateCheckTimeoutSeconds)
    while ($true) {
        try {
            'Check the state of the VM "{0}".' -f $VMName | Write-ScriptLog
            $vmState = (Get-VM -VMName $VMName).State
            if ($vmState -eq 'Running') {
                break
            }
        }
        catch {
            # NOTE: In a rare case, we need to wait for unmount of the VHD.
            New-ExceptionMessage -ErrorRecord $_ -AsHandled | Write-ScriptLog -Level Warning
        }

        Start-Sleep -Seconds 5

        if ([System.DateTime]::Now -gt $vmStateCheckTimeout) {
            throw 'The VM "{0}" did not reach the Running state in {1} seconds. It is currently in the "{2}" state.' -f $VMName, $vmStateCheckTimeoutSeconds, $vmState
        }
    }
    'The VM "{0}" is in the "{1}" state.' -f $VMName, $vmState | Write-ScriptLog

    # Check the VM integration service status of the VM.
    Wait-VMIntegrationServiceReady -VMName $VMName -ServiceName 'Heartbeat'
    Wait-VMIntegrationServiceReady -VMName $VMName -ServiceName 'Shutdown'

    # Check the name resolution by LLMNR.
    $llmnrCheckTimeoutSeconds = 300
    $llmnrCheckTimeout = [System.DateTime]::Now.AddSeconds($llmnrCheckTimeoutSeconds)
    while ($true) {
        'Check the name resolution by LLMNR of the VM "{0}".' -f $VMName | Write-ScriptLog
        $result = Resolve-DnsName -Name $VMName -Type A -LlmnrOnly -ErrorAction Ignore
        if ($result -ne $null) {
            break
        }

        Start-Sleep -Seconds 5

        if ([System.DateTime]::Now -gt $llmnrCheckTimeout) {
            throw 'The VM''s name "{0}" did not resolve in {1} seconds.' -f $VMName, $llmnrCheckTimeoutSeconds
        }
    }
    'Could resolve the VM''s name "{0}" by LLMNR.' -f $VMName | Write-ScriptLog

    # Check the WinRM connectivity of the VM.
    # $winRmCheckTimeoutSeconds = 300
    # $winRmCheckTimeout = [System.DateTime]::Now.AddSeconds($winRmCheckTimeoutSeconds)
    # while ($true) {
    #     'Check the WinRM connectivity (TCP 5985) of the VM "{0}".' -f $VMName | Write-ScriptLog
    #     $isTcpTestSucceeded = (Test-NetConnection -ComputerName $VMName -Port 5985).TcpTestSucceeded
    #     if ($isTcpTestSucceeded) {
    #         break
    #     }

    #     Start-Sleep -Seconds 5

    #     if ([System.DateTime]::Now -gt $winRmCheckTimeout) {
    #         throw 'Did not connect to the VM "{0}" via WinRM port (TCP 5985) in {1} seconds.' -f $VMName, $winRmCheckTimeoutSeconds
    #     }
    # }
    # 'Could connect to the VM "{0}" via WinRM port (TCP 5985).' -f $VMName | Write-ScriptLog
}

function Wait-VMIntegrationServiceReady {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true)]
        [string] $VMName,

        [Parameter(Mandatory = $true)]
        [string] $ServiceName
    )

    $statusCheckTimeoutSeconds = 300
    $statusCheckTimeout = [System.DateTime]::Now.AddSeconds($statusCheckTimeoutSeconds)
    while ($true) {
        'Check the {0} service status of the VM "{1}".' -f $ServiceName, $VMName | Write-ScriptLog
        $serviceStatus = (Get-VMIntegrationService -VMName $VMName -Name $ServiceName).PrimaryOperationalStatus
        if ($serviceStatus -eq 'Ok') {
            break
        }

        Start-Sleep -Seconds 5

        if ([System.DateTime]::Now -gt $statusCheckTimeout) {
            throw 'The {0} service of the VM "{1}" did not reach the Ok status in {2} seconds. It is currently in the "{3}" status.' -f $ServiceName, $VMName, $statusCheckTimeoutSeconds, $serviceStatus
        }
    }
    'The {0} service of the VM "{1}" is the "{2}" status.' -f $ServiceName, $VMName, $serviceStatus | Write-ScriptLog
}

# A sync event name for blocking the AD DS operations.
$script:addsDcDeploymentCompletionSyncEventName = 'Local\hcilab-adds-dc-deployment-completion'
$script:addsDcDeploymentCompletionWaitHandle = $null

function Block-AddsDomainOperation {
    [CmdletBinding()]
    param ()

    'Block the AD DS domain operations until the AD DS domain controller VM deployment is completed.' | Write-ScriptLog
    $script:addsDcDeploymentCompletionWaitHandle = [System.Threading.EventWaitHandle]::new(
        $false,
        [System.Threading.EventResetMode]::ManualReset,
        $script:addsDcDeploymentCompletionSyncEventName
    )
}

function Unblock-AddsDomainOperation {
    [CmdletBinding()]
    param ()

    try {
        if ($script:addsDcDeploymentCompletionWaitHandle -eq $null) {
            throw 'The wait event handle for AD DS VM ready is not initialized.'
        }
        $script:addsDcDeploymentCompletionWaitHandle.Set()
        'Unblocked the AD DS domain operations. The AD DS domain controller VM has been deployed.' | Write-ScriptLog
    }
    finally {
        $script:addsDcDeploymentCompletionWaitHandle.Dispose()
    }
}

function Wait-AddsDcDeploymentCompletion {
    [CmdletBinding()]
    param ()

    $waitHandle = $null
    if ([System.Threading.EventWaitHandle]::TryOpenExisting($script:addsDcDeploymentCompletionSyncEventName, [ref] $waitHandle)) {
        try {
            'Wait for the AD DS domain controller deployment completion.' | Write-ScriptLog
            $waitHandle.WaitOne()
            'The AD DS domain controller has been deployed.' | Write-ScriptLog
        }
        finally {
            $waitHandle.Dispose()
        }
    }
    else {
        'The AD DS domain controller is already deployed. (The wait handle did not exist)' | Write-ScriptLog
    }
}

function Wait-DomainControllerServiceReady {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true)]
        [string] $AddsDcVMName,

        [Parameter(Mandatory = $true)]
        [string] $AddsDcComputerName,

        [Parameter(Mandatory = $true)]
        [PSCredential] $Credential,

        [Parameter(Mandatory = $false)]
        [ValidateRange(0, 3600)]
        [int] $RetryIntervalSeconds = 15,

        [Parameter(Mandatory = $false)]
        [TimeSpan] $RetryTimeout = (New-TimeSpan -Minutes 30)
    )

    $startTime = Get-Date
    while ((Get-Date) -lt ($startTime + $RetryTimeout)) {
        try {
            $params = @{
                VMName       = $AddsDcVMName
                Credential   = $Credential
                ArgumentList = $AddsDcComputerName
                ScriptBlock  = {
                    $dcComputerName = $args[0]
                    (Get-ADDomainController -Server $dcComputerName).Enabled
                }
                ErrorAction  = [Management.Automation.ActionPreference]::Stop
            }
            if ((Invoke-Command @params) -eq $true) {
                'The AD DS domain controller is ready.' | Write-ScriptLog
                return
            }
        }
        catch {
            if ($_.FullyQualifiedErrorId -eq '2100,PSSessionStateBroken') {
                # NOTE: When this exception continued to happen, PowerShell Direct capability was never recovered until reboot the AD DS domain controller VM.
                # Exception: System.Management.Automation.Remoting.PSRemotingTransportException
                # FullyQualifiedErrorId: 2100,PSSessionStateBroken
                # The background process reported an error with the following message: "The Hyper-V socket target process has ended.".
                '{0} (ExceptionMessage: {1} | Exception: {2} | FullyQualifiedErrorId: {3} | CategoryInfo: {4} | ErrorDetailsMessage: {5})' -f @(
                    'Restart the AD DS domain controller VM due to PowerShell Remoting transport exception.',
                    $_.Exception.Message,
                    $_.Exception.GetType().FullName,
                    $_.FullyQualifiedErrorId,
                    $_.CategoryInfo.ToString(),
                    $_.ErrorDetails.Message
                ) | Write-ScriptLog -Level Warning

                $waitHandle = CreateWaitHandleForSerialization -SyncEventName 'Local\hcilab-adds-dc-vm-reboot'
                'Wait for the turn to doing the AD DS domain controller VM reboot.' | Write-ScriptLog
                $waitHandle.WaitOne()
                'Acquired the turn to doing the AD DS domain controller VM reboot.' | Write-ScriptLog
    
                try {
                    $uptimeThresholdMinutes = 15
                    $addsDcVM = Get-VM -Name $AddsDcVMName
                    # NOTE: Skip rebooting if the VM is young because it means the VM already rebooted recently by other jobs.
                    if ($addsDcVM.UpTime -gt (New-TimeSpan -Minutes $uptimeThresholdMinutes)) {
                        'Stop the AD DS domain controller VM due to PowerShell Direct exception.' | Write-ScriptLog
                        Stop-VM -Name $AddsDcVMName -ErrorAction Continue
            
                        'Start the AD DS domain controller VM due to PowerShell Direct exception.' | Write-ScriptLog
                        Start-VM -Name $AddsDcVMName -ErrorAction Continue
                    }
                    else {
                        'Skip the AD DS domain controller VM rebooting because the VM''s uptime is too short (less than {0} minutes).' -f $uptimeThresholdMinutes | Write-ScriptLog
                    }
                }
                finally {
                    'Release the turn to doing the AD DS domain controller VM reboot.' | Write-ScriptLog
                    $waitHandle.Set()
                    $waitHandle.Dispose()
                }
            }
            else {
                '{0} (ExceptionMessage: {1} | Exception: {2} | FullyQualifiedErrorId: {3} | CategoryInfo: {4} | ErrorDetailsMessage: {5})' -f @(
                    'Probing AD DS domain controller ready state...',
                    $_.Exception.Message,
                    $_.Exception.GetType().FullName,
                    $_.FullyQualifiedErrorId,
                    $_.CategoryInfo.ToString(),
                    $_.ErrorDetails.Message
                ) | Write-ScriptLog -Level Warning
            }
        }
        Start-Sleep -Seconds $RetryIntervalSeconds
    }

    throw 'The AD DS domain controller "{0}" was not ready in the acceptable time ({1}).' -f $AddsDcVMName, $RetryTimeout.ToString()
}

function New-LogonCredential {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $false)]
        [AllowEmptyString()]
        [string] $DomainFqdn = '',

        [Parameter(Mandatory = $false)]
        [string] $UserName = 'Administrator',

        [Parameter(Mandatory = $true)]
        [securestring] $Password
    )

    $userName = if ($DomainFqdn -eq '') { $UserName } else { '{0}\{1}' -f $DomainFqdn, $UserName }
    return [System.Management.Automation.PSCredential]::new($userName, $Password)
}

function Add-VMToADDomain {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true)]
        [string] $VMName,

        [Parameter(Mandatory = $true)]
        [PSCredential] $LocalAdminCredential,

        [Parameter(Mandatory = $true)]
        [string] $DomainFqdn,

        [Parameter(Mandatory = $true)]
        [PSCredential] $DomainAdminCredential,

        [Parameter(Mandatory = $false)]
        [ValidateRange(0, 3600)]
        [int] $RetryIntervalSeconds = 15,

        [Parameter(Mandatory = $false)]
        [TimeSpan] $RetryTimeout = (New-TimeSpan -Minutes 30)
    )

    'Join the "{0}" VM to the AD domain "{1}".' -f $VMName, $DomainFqdn | Write-ScriptLog

    $startTime = Get-Date
    while ((Get-Date) -lt ($startTime + $RetryTimeout)) {
        try {
            # NOTE: Domain joining will fail sometimes due to AD DS domain controller VM state.
            $params = @{
                VMName       = $VMName
                Credential   = $LocalAdminCredential
                ArgumentList = $DomainFqdn, $DomainAdminCredential
                ScriptBlock  = {
                    $domainFqdn = $args[0]
                    $domainAdminCredential = $args[1]
                    Add-Computer -DomainName $domainFqdn -Credential $domainAdminCredential
                }
                ErrorAction  = [Management.Automation.ActionPreference]::Stop
            }
            Invoke-Command @params
            'Join the "{0}" VM to the AD domain "{1}" completed.' -f $VMName, $DomainFqdn | Write-ScriptLog
            return
        }
        catch {
            '{0} (ExceptionMessage: {1} | Exception: {2} | FullyQualifiedErrorId: {3} | CategoryInfo: {4} | ErrorDetailsMessage: {5})' -f @(
                ('Will retry join the VM "{0}" to the AD domain "{1}"... ' -f $VMName, $DomainFqdn),
                $_.Exception.Message,
                $_.Exception.GetType().FullName,
                $_.FullyQualifiedErrorId,
                $_.CategoryInfo.ToString(),
                $_.ErrorDetails.Message
            ) | Write-ScriptLog -Level Warning
        }
        Start-Sleep -Seconds $RetryIntervalSeconds
    }

    throw 'Domain join the "{0}" VM to the AD domain "{1}" was not complete in the acceptable time ({2}).' -f $VMName, $DomainFqdn, $RetryTimeout.ToString()
}

function New-PSDirectSession {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true)]
        [string] $VMName,

        [Parameter(Mandatory = $true)]
        [PSCredential] $Credential
    )

    $ATTEMPT_LIMIT = 5
    for ($attempt = 0; $attempt -lt $ATTEMPT_LIMIT; $attempt++) {
        try {
            'Create a new PowerShell Direct session to "{0}" with "{1}".' -f $VMName, $Credential.UserName | Write-ScriptLog
            $pss = New-PSSession -VMName $VMName -Credential $Credential -Name ('"{0}" with "{1}"' -f $VMName, $Credential.UserName)
            'Create a new PowerShell Direct session to "{0}" with "{1}" succeeded.' -f $VMName, $Credential.UserName | Write-ScriptLog
            return $pss
        }
        catch {
            'Create a new PowerShell Direct session to "{0}" with "{1}" failed. It will retry.' -f $VMName, $Credential.UserName | Write-ScriptLog -Level Warning
            New-ExceptionMessage -ErrorRecord $_ -AsHandled | Write-ScriptLog -Level Warning
            Start-Sleep -Seconds 5
        }
    }

    $exceptionMessage = 'Create a new PowerShell Direct session to "{0}" with "{1}" failed {2} times.' -f $VMName, $Credential.UserName, $attemptLimit
    $exceptionMessage | Write-ScriptLog -Level Error
    throw $exceptionMessage
}

function Remove-PSDirectSession {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true)]
        [System.Management.Automation.Runspaces.PSSession] $Session
    )

    'Delete a PowerShell Direct session to {0}.' -f $Session.Name | Write-ScriptLog
    Remove-PSSession -Session $Session
    'Delete a PowerShell Direct session to {0} succeeded.' -f $Session.Name | Write-ScriptLog
}

function Invoke-PSDirectSessionGroundwork {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true)]
        [System.Management.Automation.Runspaces.PSSession] $Session,

        [Parameter(Mandatory = $false)]
        [string[]] $ImportModuleInVM = @()
    )

    $params = @{
        Session      = $Session
        ArgumentList = $ImportModuleInVM
    }
    Invoke-Command @params -ScriptBlock {
        param (
            [Parameter(Mandatory = $true)]
            [string[]] $ImportModuleInVM
        )
    
        $ErrorActionPreference = [Management.Automation.ActionPreference]::Stop
        $WarningPreference = [Management.Automation.ActionPreference]::Continue
        $VerbosePreference = [Management.Automation.ActionPreference]::Continue
        $DebugPreference = [Management.Automation.ActionPreference]::SilentlyContinue
        $ProgressPreference = [Management.Automation.ActionPreference]::SilentlyContinue

        # Import the modules.
        if ($ImportModuleInVM.Length -ne 0) {
            Import-Module -Name $ImportModuleInVM -Force
        }
    }
}

function Copy-FileIntoVM {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true)]
        [string] $VMName,

        [Parameter(Mandatory = $true)]
        [PSCredential] $Credential,

        [Parameter(Mandatory = $true)]
        [string[]] $SourceFilePath,

        [Parameter(Mandatory = $true)]
        [string] $DestinationPathInVM
    )

    try {
        $pss = New-PSDirectSession -VMName $VMName -Credential $Credential

        # Copy files into the VM one by one to traceability when raise exception.
        $filePathsInVM = @()
        $filePathsInVM += foreach ($filePath in $SourceFilePath) {
            $filePathInVM = [IO.Path]::Combine($DestinationPathInVM, [IO.Path]::GetFileName($filePath))
            'Copy from the "{0}" on the lab host to the "{1}" in the VM "{2}".' -f $filePath, $filePathInVM, $pss.VMName | Write-ScriptLog
            # The destination file will be overwritten if it already exists.
            Copy-Item -ToSession $pss -LiteralPath $filePath -Destination $filePathInVM
            'Copy from the "{0}" on the lab host to the "{1}" in the VM "{2}" succeeded.' -f $filePath, $filePathInVM, $pss.VMName | Write-ScriptLog
            $filePathInVM  # Return the file path in the VM.
        }

        return $filePathsInVM
    }
    finally {
        if ($pss) {
            Remove-PSDirectSession -Session $pss
        }
    }
}

function Remove-FileWithinVM {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true)]
        [string] $VMName,

        [Parameter(Mandatory = $true)]
        [PSCredential] $Credential,

        [Parameter(Mandatory = $true)]
        [string[]] $FilePathToRemoveInVM,

        [Parameter(Mandatory = $false)]
        [string[]] $ImportModuleInVM = @()
    )

    $ATTEMPT_LIMIT = 5
    for ($attempt = 0; $attempt -lt $ATTEMPT_LIMIT; $attempt++) {
        try {
            $pss = New-PSDirectSession -VMName $VMName -Credential $Credential
            Invoke-PSDirectSessionGroundwork -Session $pss -ImportModuleInVM $ImportModuleInVM

            # Remove the files within the VM.
            $params = @{
                Session      = $pss
                ArgumentList = $FilePathToRemoveInVM
            }
            Invoke-Command @params -ScriptBlock {
                param (
                    [Parameter(Mandatory = $true)]
                    [string[]] $FilePathToRemove
                )

                # Delete files one by one for traceability when raise exception.
                foreach ($filePath in $FilePathToRemove) {
                    if (Test-Path -LiteralPath $filePath) {
                        'Delete the "{0}" within the VM "{1}".' -f $filePath, $env:ComputerName | Write-ScriptLog
                        Remove-Item -LiteralPath $filePath -Force
                        'Delete the "{0}" within the VM "{1}" succeeded.' -f $filePath, $env:ComputerName | Write-ScriptLog
                    }
                    else {
                        'The "{0}" within the VM "{1}" does not exist.' -f $filePath, $env:ComputerName | Write-ScriptLog
                    }
                }
            }
            return
        }
        catch {
            'Delete files within the VM failed.' | Write-ScriptLog -Level Warning
            New-ExceptionMessage -ErrorRecord $_ -AsHandled | Write-ScriptLog -Level Warning
            Start-Sleep -Seconds 5
        }
        finally {
            if ($pss) {
                Remove-PSDirectSession -Session $pss
            }
        }
    }

    $exceptionMessage = 'The file delete operation within the VM "{0}" with "{1}" failed {2} times.' -f $VMName, $Credential.UserName, $attemptLimit
    $exceptionMessage | Write-ScriptLog -Level Error
    throw $exceptionMessage
}

function Invoke-CommandWithinVM {
    param (
        [Parameter(Mandatory = $true)]
        [string] $VMName,

        [Parameter(Mandatory = $true)]
        [PSCredential] $Credential,

        [Parameter(Mandatory = $true)]
        [ScriptBlock] $ScriptBlock,

        [Parameter(Mandatory = $false)]
        [Object[]] $ScriptBlockParamList,

        [Parameter(Mandatory = $false)]
        [switch] $WithRetry,

        [Parameter(Mandatory = $false)]
        [string[]] $ImportModuleInVM = @()
    )

    $attemptLimit = if ($WithRetry) { 5 } else { 1 }
    for ($attempt = 0; $attempt -lt $attemptLimit; $attempt++) {
        try {
            $pss = New-PSDirectSession -VMName $VMName -Credential $Credential
            Invoke-PSDirectSessionGroundwork -Session $pss -ImportModuleInVM $ImportModuleInVM

            # Invoke the script block within the VM.
            $params = @{
                Session     = $pss
                ScriptBlock = $ScriptBlock
            }
            if ($PSBoundParameters.ContainsKey('ScriptBlockParamList')) {
                $params.ArgumentList = $ScriptBlockParamList
            }
            Invoke-Command @params
            return
        }
        catch {
            'The script block invocation within the VM "{0}" with "{1}" failed.' -f $VMName, $Credential.UserName | Write-ScriptLog -Level Warning
            New-ExceptionMessage -ErrorRecord $_ -AsHandled | Write-ScriptLog -Level Warning
            Start-Sleep -Seconds 5
        }
        finally {
            if ($pss) {
                Remove-PSDirectSession -Session $pss
            }
        }
    }

    $exceptionMessage = 'The script block invocation within the VM "{0}" with "{1}" failed {2} times.' -f $VMName, $Credential.UserName, $attemptLimit
    $exceptionMessage | Write-ScriptLog -Level Error
    throw $exceptionMessage
}

function New-ShortcutFile {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true)]
        [string] $ShortcutFilePath,

        [Parameter(Mandatory = $true)]
        [string] $TargetPath,

        [Parameter(Mandatory = $false)]
        [string] $Arguments,

        [Parameter(Mandatory = $false)]
        [string] $Description,

        [Parameter(Mandatory = $false)]
        [string] $IconLocation
    )

    'Create a shortcut file "{0}".' -f $ShortcutFilePath | Write-ScriptLog
    $wshShell = New-Object -ComObject 'WScript.Shell'
    $shortcut = $wshShell.CreateShortcut($ShortcutFilePath)
    $shortcut.TargetPath = $TargetPath
    if ($PSBoundParameters.ContainsKey('Arguments')) { $shortcut.Arguments = $Arguments }
    if ($PSBoundParameters.ContainsKey('Description')) { $shortcut.Description = $Description }
    if ($PSBoundParameters.ContainsKey('IconLocation')) { $shortcut.IconLocation = $IconLocation }
    $shortcut.Save()
    'Create a shortcut file "{0}" completed.' -f $ShortcutFilePath | Write-ScriptLog
}

# function New-WacConnectionFileEntry {
#     [CmdletBinding()]
#     param (
#         [Parameter(Mandatory = $true)]
#         [string] $Name,

#         [Parameter(Mandatory = $true)]
#         [ValidateSet('msft.sme.connection-type.server', 'msft.sme.connection-type.cluster')]
#         [string] $Type,

#         [Parameter(Mandatory = $false)]
#         [AllowEmptyCollection()]
#         [string[]] $Tag = @(),

#         [Parameter(Mandatory = $false)]
#         [AllowEmptyString()]
#         [string] $GroupId = ''
#     )

#     $entry = @{
#         Name = $Name
#         Type = $Type
#         Tags = $Tag -join '|'
#         GroupId = $GroupId
#     }
#     return [PSCustomObject] $entry
# }

# function New-WacConnectionFileContent {
#     [CmdletBinding()]
#     param (
#         [Parameter(Mandatory = $true)]
#         [PSCustomObject[]] $ConnectionEntry
#     )

#     $builder = [System.Text.StringBuilder]::new()
#     [void] $builder.AppendLine('"name","type","tags","groupId"')
#     foreach ($entry in $ConnectionEntry) {
#         $values = @(
#             ('"' + $entry.Name + '"'),
#             ('"' + $entry.Type + '"'),
#             ('"' + $entry.Tags + '"'),
#             ('"' + $entry.GroupId + '"')
#         )
#         [void] $builder.AppendLine($values -join ',')
#     }
#     return $builder.ToString()
# }

$exportFunctions = @(
    'ConvertFrom-Jsonc',
    'Out-FileUtf8NoBom',
    'Select-UniquePSObject',
    'Add-NestedHashtableValue',
    'New-ExceptionMessage',
    'New-LogFileName',
    'Start-ScriptLogging',
    'Stop-ScriptLogging',
    'Set-ScriptLogDefaultContext',
    'Write-ScriptLog',
    'Get-LabDeploymentConfig',
    'Get-MaterialInventoryFilePath',
    'Get-Secret',
    'Invoke-FileDownload',
    'New-RegistryKey',
    'Format-HciNodeName',
    'Invoke-VHDSpecialization',
    'Stop-VMSurely',
    'Wait-PowerShellDirectReady',
    'Start-VMWithRety',
    'Wait-VMReady',
    'Block-AddsDomainOperation',
    'Unblock-AddsDomainOperation',
    'Wait-AddsDcDeploymentCompletion',
    'Wait-DomainControllerServiceReady',
    'New-LogonCredential',
    'Add-VMToADDomain',
    'Copy-FileIntoVM',
    'Remove-FileWithinVM',
    'Invoke-CommandWithinVM'
    'New-ShortcutFile'
    # 'New-WacConnectionFileEntry',
    # 'New-WacConnectionFileContent'
)
Export-ModuleMember -Function $exportFunctions

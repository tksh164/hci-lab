# Tutorial: Deploy Azure Local using PowerShell with Azure Local Lab

> **Note:** This tutorial is based on Azure Local 2605.

This tutorial describes the Azure Local deployment sequence with Azure Local Lab. The Azure Local deployment sequence has [6 steps](https://learn.microsoft.com/azure/azure-local/deploy/deployment-introduction). Azure Local Lab provides automation of steps 1 to 3.

| Step | Step # in Azure Local deployment sequence | Step # in this tutorial |
| ---- | :--: | :--: |
| Prepare Active Directory | 1 | 1 |
| Download the operating system | 2 | 1 |
| Install the OS to the machines | 3 | 1 |
| Set up subscription permissions | 4 | 2 |
| Register Azure Local machines with Azure Arc | 5 | 3 |
| Deploy the system | 6 | 4 |

We recommend that you quickly review the [Lab tour](https://github.com/tksh164/hci-lab/blob/main/docs/hci-lab-tour.md) before starting the Azure Local Lab deployment to familiarize yourself with Azure Local Lab.

## 1. Deploy Azure Local Lab environment

This step covers [Step 1: Prepare Active Directory](https://learn.microsoft.com/azure/azure-local/deploy/deployment-prep-active-directory), [Step 2: Download the operating system](https://learn.microsoft.com/azure/azure-local/deploy/download-23h2-software) and [Step 3A: Install OS manually via ISO](https://learn.microsoft.com/azure/azure-local/deploy/deployment-install-os).

1. Open the Azure portal from the **Deploy to Azure** button on the [README](https://github.com/tksh164/hci-lab/blob/main/README.md) to deploy your lab environment. To keep the README open, use Ctrl + Click to open the Azure portal in a new tab.

    > **Tip:** The only difference between languages is the UI language displayed when you deploy your lab environment in the Azure portal. The language does not affect the lab environment you deploy.

    > **Tip:** We recommend choosing **Yes, I trust the authors** to use the user friendly deployment UI. Read the [FAQ](./hci-lab-tour.md#why-the-trust-confirmation-message-shown-when-opening-deploy-to-azure) for details.

2. Fill out required fields in the UI form.

    **Basics tab**

    - **Project details**
        - **Subscription:** Select a subscription to deploy your Azure Local Lab.
        - **Resource group:** Select a resource group to deploy your Azure Local Lab.

    - **Instance details**
        - **Region:** Select a region to deploy your Azure Local Lab resources.
        - **Lab host VM name:** Specify your Azure Local Lab host VM's name.
        - **Size:** Select your lab host VM size. The default VM size or larger is recommended.

    - **Administrator account**
        - **Username:** Specify the username for your Azure Local Lab host VM. This username will also be used for Hyper-V VMs in your Azure Local Lab environment.
        - **Password:** Specify the password for your Azure Local Lab host VM. This password will also be used for Hyper-V VMs in your Azure Local Lab environment.
        - **Confirm password:** Re-enter the password for confirmation.

    - **Azure Hybrid Benefit**
        - You can apply Azure Hybrid Benefit if you have an eligible Windows Server license with Software Assurance or Windows Server subscription.

    **Lab host tab**

    - **Disks**
        - **OS disk type:** Select the lab host VM's OS disk type. It is recommended to use the default value.
        - **Data disk type:** Select the lab host VM's data disk type. It is recommended to use the default value.

    - **Data volume**
        - **Data volume capacity:** Select the data volume capacity. All assets in your lab are stored on this volume. It is recommended to use the default volume size or larger.

    - **Azure Bastion Developer**
        - Select **Enable** if you want to use Azure Bastion to access your lab host VM. Bastion Developer is a free, lightweight offering of the Azure Bastion service. It is ideal for Dev/Test users who want to securely connect to VMs. It is recommended to select **Enable** even if you plan to connect to your lab host via any Remote Desktop client because there is no tradeoff.

    - **Apps**
        - **Visual Studio Code:** Select this if you want to install Visual Studio Code on your Azure Local lab host VM.

    - **Auto-shutdown**
        - **Auto-shutdown:** Enable this if you want to use the auto-shutdown feature.

    **Azure Local tab**

    - **Machine configuration**
        - **Operating system:** Use the default value in the case of this tutorial. The default value is the latest Azure Local release.
        - **Number of machines:** Select how many Azure Local machines you want for your Azure Local Lab. In this tutorial, use the default value.

    **Active Directory tab**

    - **Active Directory domain**
        - **AD domain FQDN:** The Active Directory domain FQDN for your Azure Local Lab environment. Leave default for this tutorial.

    - **Preparation for Azure Local deployment**
        - **Active Directory preparation for Azure Local deployment:** Select **Prepare Active Directory** for this tutorial. By selecting this, [Step 1: Prepare Active Directory](https://learn.microsoft.com/azure/azure-local/deploy/deployment-prep-active-directory) will be done during Azure Local Lab deployment.
        - **AD organization unit (OU) for Azure Local:** Use the default value for this tutorial.
        - **Lifecycle Manager (LCM) user account name:** Use the default value for this tutorial.

    **Peripheral servers tab**

    - **General configuration**
        - **Culture:** Use the default value **English (en-US)** for this tutorial. This option specifies the display language, locale, and input method of the operating systems for peripheral servers in your lab environment.
        - **Time zone:** Use the default value **(UTC) Coordinated Universal Time** for this tutorial. This option specifies the time zone of the operating systems for peripheral servers in your lab environment.
        - **Operating system's updates:** Use the default value **Not install** for this tutorial.

    - **Tools on the workbox machine**
        - **Configurator App for Azure Local:** Use the default value **Install** for this tutorial. We will use the Configurator App in the later steps.
        - **Windows Admin Center:** Leave with default value for this tutorial.

    **Advanced options tab**

    You can skip this tab because there are no necessary settings for this tutorial. Click **Next**.

    **Review + create tab**

    Click **Create** to start your Azure Local Lab deployment. The deployment process will take 30 to 40 minutes.

## 2. Set up the required permissions on your subscription to deploy Azure Local

This step covers [Step 4: Set up subscription permissions](https://learn.microsoft.com/azure/azure-local/deploy/deployment-arc-register-server-permissions).

1. Register required resource providers. Make sure that your Azure subscription is registered with the required resource providers. To register, you must be an **Owner** or **Contributor** on your subscription. You can also ask the administrator of your Azure subscription to register them.

    ```powershell
    $providerNamespaces = @(
        'Microsoft.HybridCompute'
        'Microsoft.GuestConfiguration'
        'Microsoft.HybridConnectivity'
        'Microsoft.AzureStackHCI'
        'Microsoft.Kubernetes'
        'Microsoft.KubernetesConfiguration'
        'Microsoft.ExtendedLocation'
        'Microsoft.ResourceConnector'
        'Microsoft.HybridContainerService'
        'Microsoft.Attestation'
        'Microsoft.Storage'
        'Microsoft.Insights'
        'Microsoft.KeyVault'
    )

    # Register required resource providers.
    $providerNamespaces |% { Register-AzResourceProvider -ProviderNamespace $_ }

    # Check the registration state of the required resource providers. All resource providers should show as "Registered".
    Get-AzResourceProvider -ProviderNamespace $providerNamespaces | Group-Object -Property 'RegistrationState'
    ```

2. Verify roles on the resource group to register machines as Arc resources. Make sure that you have either the **Owner** role on the resource group or the following roles on the resource group where the machines are provisioned as Arc resources.

    - Azure Connected Machine Onboarding
    - Azure Connected Machine Resource Administrator

    In this tutorial, we will register machines to the same resource group that we deployed Azure Local Lab in the previous step.

3. Verify roles on the resource group that is used to register machines as Arc resources to deploy the Azure Local instance for the later steps. Assign the following permissions to the user who deploys the Azure Local instance.

    - Key Vault Data Access Administrator
    - Key Vault Secrets Officer
    - Key Vault Contributor
    - Storage Account Contributor

    In this tutorial, we will deploy the Azure Local instance into the same resource group that we deployed Azure Local Lab in the previous step.

4. Verify roles on the Azure subscription for Azure Local deployment. Assign the following roles to the user who deploys the Azure Local instance.

    - Azure Stack HCI Administrator
    - Reader

**Summary of roles for this tutorial:**

| Purpose | Scope | Roles | Assign access to | Notes |
| ---- | ---- | ---- | ---- | ---- |
| Arc Machine registration | The **resource group** that you specify in **1. Deploy Azure Local Lab environment** | Require one of them: <ul><li>Owner</li><li>Azure Connected Machine Onboarding and Azure Connected Machine Resource Administrator</li></ul> | The user who registers the machines as Arc resources. In this tutorial, that's you. | You don't need to worry about these permissions if you have the **Owner** role on the Azure subscription because the permissions are inherited from the Azure subscription down to the resource group. |
| Azure Local instance deployment | The **resource group** that you specify in **1. Deploy Azure Local Lab environment** | Require all: <ul><li>Key Vault Data Access Administrator</li><li>Key Vault Secrets Officer</li><li>Key Vault Contributor</li><li>Storage Account Contributor</li></ul> | The user who deploys the Azure Local instance. In this tutorial, that's you. | You can actually skip preparation for these permissions because they are granted during the Azure Local instance deployment via the Azure portal. |
| Azure Local instance deployment | The **Azure subscription** that you specify in **1. Deploy Azure Local Lab environment** | Require all: <ul><li>Azure Stack HCI Administrator</li><li>Reader</li></ul> | The user who deploys the Azure Local instance. In this tutorial, that's you. | The **Reader** role is not required if you have the **Owner** role on the Azure subscription. The **Owner** role is a superset role of the **Reader** role. |

> **Tip:** Actually, for this tutorial, you need to configure only the **Azure Stack HCI Administrator** role if you have the **Owner** role of the Azure subscription.

## 3. Register Azure Local machines with Azure Arc using PowerShell

This step covers [Step 5A: Register Azure Local machines with Azure Arc, without using the Arc gateway](https://learn.microsoft.com/azure/azure-local/deploy/deployment-without-azure-arc-gateway).

1. You need to allow Remote Desktop access to your lab host Azure VM from your local machine. You can do this by [Enable just-in-time access](https://learn.microsoft.com/azure/defender-for-cloud/enable-just-in-time-access) or [add an inbound security rule to the Network Security Group](https://learn.microsoft.com/azure/virtual-network/tutorial-filter-network-traffic?tabs=portal#create-security-rules). The recommended way is using JIT VM access.

2. Connect to your lab host Azure VM by using your preferred Remote Desktop client. To connect, use the credentials you specified in **1. Deploy Azure Local Lab environment**.

3. Connect to your Azure Local machine via PowerShell remote session with the local administrator credentials. The password is the one you specified as the password of the Administrator account in **1. Deploy Azure Local Lab environment**.

    ```powershell
    $cred = Get-Credential -UserName 'Administrator' -Message 'Enter the local administrator password.'
    Enter-PSSession -VMName 'machine01' -credential $cred
    ```

4. Run the following commands in the PowerShell remote session to registering your Azure Local machine to Azure as an Arc Machine.

    ```powershell
    # Define the tenant you will use to register your machine as Arc Machine.
    $tenantId = 'YourTenantID'

    # Define the subscription where you want to register your machine as Arc Machine.
    $subscriptionId = 'YourSubscriptionID'

    # Define the resource group where you want to register your machine as Arc Machine.
    $resourceGroup = 'YourResourceGroupName'

    # Define the region to use to register your machine as Arc Machine.
    # Do not use spaces or capital letters when defining region.
    $region = 'japaneast'

    # Invoke the registration.
    $params = @{
        TenantID       = $tenantId
        SubscriptionID = $subscriptionId
        ResourceGroup  = $resourceGroup
        Region         = $region
        Cloud          = 'AzureCloud'
    }
    Invoke-AzStackHciArcInitialization @params
    ```

5. The Invoke-AzStackHciArcInitialization cmdlet shows a device code for authenticate to register the machine as an Arc Machine. Enter the code and complete authentication on [https://login.microsoft.com/device](https://login.microsoft.com/device) by using any device.

    ```powershell
    WARNING:
    To sign in, open https://login.microsoft.com/device and enter code: XXXXXXXXX
    ```

6. After authentication completes, the Invoke-AzStackHciArcInitialization cmdlet may show availale solution updates. Select the latest solution update and continue with it. The zero-day solution update installation will download selected solution update and apply it. The installation process takes about 2 hours. The machine reboots a few times during the solution update installation.

    If no solution update is available, the cmdlet starts Azure Arc registration. In this case, skip remaining steps and go to step 12.

    ```powershell
    Checking for available updates...

    Available solution updates:
    1. Azure Local Version 2611 - Solution Version: 12.2611.1004.13
    2. Azure Local Version 2611 - Solution Version: 12.2611.1004.12
    3. Azure Local Version 2611 - Solution Version: 12.2611.1004.10
    4. Azure Local Version 2610 - Solution Version: 12.2610.1004.59
    5. Azure Local Version 2610 - Solution Version: 12.2610.1004.57
    6. Azure Local Version 2610 - Solution Version: 12.2610.1004.41

    Please select an update option (1-6): 1
    ```

7. The PowerShell remote session ends with the following error message when the machine restarts.

    ```powershell
    The background process reported an error with the following message: "The Hyper-V socket target process has ended.".
        + CategoryInfo          : ResourceUnavailable: (:) [], ParentContainsErrorRecordException
        + FullyQualifiedErrorId : System.Management.Automation.Remoting.PSRemotingDataStructureException
    ```

8. Open the machine's console by running the following command to access machine's console. Close the Enhanced Session settings window by selecting the X button in the upport-right corner if that window shows.

    ```powershell
    vmconnect localhost machine01
    ```

9. Watch the machine's console and wait for completion of the solution update installation. After the solution update installation is complete, the machine's console displays `Press Ctrl-Alt-Del to unlock`.

10. Reconnect to the machine via a PowerShell remote session.

    ```powershell
    $cred = Get-Credential -UserName 'Administrator' -Message 'Enter the local administrator password.'
    Enter-PSSession -VMName 'machine01' -credential $cred
    ```

11. Run the same command again in the PowerShell remote session. The Invoke-AzStackHciArcInitialization cmdlet requires you to authentication again. Also, the cmdlet displays solution update selection, and select the latest solution update again. But the solution update is not applicable at this time because the machine already up to date. Azure Arc registration will be complete by this command.


    ```powershell
    # Define the tenant you will use to register your machine as Arc Machine.
    $tenantId = 'YourTenantID'

    # Define the subscription where you want to register your machine as Arc Machine.
    $subscriptionId = 'YourSubscriptionID'

    # Define the resource group where you want to register your machine as Arc Machine.
    $resourceGroup = 'YourResourceGroupName'

    # Define the region to use to register your machine as Arc Machine.
    # Do not use spaces or capital letters when defining region.
    $region = 'japaneast'

    # Invoke the registration.
    $params = @{
        TenantID       = $tenantId
        SubscriptionID = $subscriptionId
        ResourceGroup  = $resourceGroup
        Region         = $region
        Cloud          = 'AzureCloud'
    }
    Invoke-AzStackHciArcInitialization @params
    ```

12. Exit the PowerShell session.

    ```powershell
    Exit-PSSession
    ```

13. Repeat the above steps for all machines.

    > **Tip:** You can register multiple machines at the same time.

## 4. Deploy the Azure Local instance via the Azure portal

This step covers [Step 6A: Deploy the system via Azure portal](https://learn.microsoft.com/azure/azure-local/deploy/deploy-via-portal).

To deploy a new Azure Local instance, search for **Azure Local** in the Azure portal, then click **Create instance**.

### 4.1 Basics tab

1. **Project details**

    - Subscription: Select a subscription to deploy the Azure Local instance. In this tutorial, select the same subscription that you selected in **1. Deploy Azure Local Lab environment**.
    - Resource group: Select a resource group to deploy the Azure Local instance. In this tutorial, select the same resource group that you selected in **1. Deploy Azure Local Lab environment**.

2. **Instance details**

    - Instance name: Specify the Azure Local instance resource name. e.g. **azloc1**
    - Region: Select a region for the Azure Local instance resource, such as **Japan East**.
    - Cluster options: Select **Standard** for this tutorial.
    - Storage options: Select **Storage Spaces Direct (S2D)** for this tutorial.

3. **Identity provider**

    - Identity provider for cluster: Select **Active Directory** for this tutorial.

4. **Select the machines to use and validate**

    1. Click **Add machines** to select the machines to deploy. In this tutorial, you can select 2 machines. Add all selectable machines. Click **Add** to begin installing the extension on Arc Machines. Wait for the extension installation to complete on all Arc Machines. It may take around 10 minutes.

    2. Click **Validate selected machines**. The validation should be successful.

    3. Select **Create a new Key Vault** and click **Create a new key vault** to create a new Key Vault for Azure Local deployment. Enter a valid Key Vault name that must be globally unique and use the default value for other fields. Then click **Create**.

    4. If a message **Insufficient permissions at resource group level. click here** is shown, click **Grant Key Vault permissions** to grant required permissions.

        > **Tip:** Azure Local deployment needs **Allow public access from all networks** setting on the newly created Key Vault. You should check the setting before going forward if your organization disables/disallows the setting by policy. In some cases, the organization provides special tags to exempt the policy.

5. Click **Next: Configuration**.

### 4.2 Configuration tab

1. Select **New configuration** on Source.

2. Click **Next: Networking**.

### 4.3 Networking tab

1. **Choose whether to use a network switch for the storage network**

    - Storage connectivity: Select **Network switch for storage** for this tutorial.

2. **Group network traffic types by intent**

    - Networking pattern: Select **Custom configuration** for this tutorial. Azure Local Lab also supports other patterns.

3. **Provide intent details**

    - Intent 1
        1. Traffic types: Select **Management** for this tutorial.
        2. Intent name: Enter the intent name. e.g. **Management**
        3. Network adapter 1: Select **Management [Microsoft Hyper-V Network Adapter] (172.16.0.11)** for this tutorial.
        4. Click **Customize network settings** in Intent 1 and change **RDMA protocol** to **Disabled** then click **Save**. Use the default value except RDMA protocol. Azure Local Lab leverages nested virtualization, which does not support any RDMA protocols.

    - Intent 2
        1. Traffic types: Select **Compute** for this tutorial.
        2. Intent name: Enter the intent name. e.g. **Compute**
        3. Network adapter 1: Select **Compute [Microsoft Hyper-V Network Adapter] (10.0.0.11)** for this tutorial.
        4. Click **Customize network settings** in Intent 2 and change **RDMA protocol** to **Disabled** then click **Save**. Use the default value except RDMA protocol.

    - Intent 3
        1. Traffic types: Select **Storage** for this tutorial.
        2. Intent name: Enter the intent name. e.g. **Storage**
        3. Network adapter 1: Select **Storage1 [Microsoft Hyper-V Network Adapter] (169.254.xx.xx)** for this tutorial.
        4. Storage Network 1 VLAN ID: Use the default value **711**.
        5. Click **Select another adapter for this traffic** in Intent 3.
        6. Network adapter 2: Select **Storage2 [Microsoft Hyper-V Network Adapter] (169.254.xx.xx)** for this tutorial.
        7. Storage Network 2 VLAN ID: Use the default value **712**.
        8. Click **Customize network settings** in Intent 3 and change **RDMA protocol** to **Disabled** then click **Save**. Use the default value except RDMA protocol.

4. **Nodes and Instance IP assignment**

    - Nodes and Instance IPs assignments: Select **Manual** for this tutorial.

5. **Allocate IP addresses to the system and services**

    1. Enter the following values.

        - Starting IP: **172.16.0.21**
        - Ending IP: **172.16.0.26**
        - Subnet mask: **255.255.255.0**
        - Default gateway: **172.16.0.1**
        - DNS server: **172.16.0.2**

    2. Click **Validate Subnet**

6. Click **Next: Management**.

### 4.4 Management tab

1. **Specify a custom location name**

    - Custom location name: Enter the location resource name. e.g. **azloc1-location**

2. **Specify system witness settings**

    - Witness type: **Cloud witness** in this tutorial. If you have an odd number of machines, it will be **No witness**.
    - Azure storage account name: Click **Create new** and enter a globally unique storage account name in **Storage account name**. Use the default value for other fields. Then click **Create**.

        > **Tip:** Azure Local deployment needs the following settings on the newly created Storage account. You should check the settings before going forward if your organization disables/disallows the setting by policy. In some cases, the organization provides special tags to exempt the policy.
        > - Allow public access from all networks
        > - Allow storage account key access

3. **Specify Active Directory details**

    - Domain: Enter **lab.internal** in this tutorial.
    - OU: Enter **OU=AzureLocal,DC=lab,DC=internal** in this tutorial.

4. **Deployment account**

    - Username: Enter **lcmuser** in this tutorial.
    - Password: Enter the password that you specified as the password of the Administrator account in **1. Deploy Azure Local Lab environment**.
    - Confirm password: Enter the same password as Password.

5. **Local administrator**

    - Username: Enter **Administrator** in this tutorial.
    - Password: Enter the password that you specified as the password of the Administrator account in **1. Deploy Azure Local Lab environment**.
    - Confirm password: Enter the same password as Password.

6. Click **Next: Security**.

### 4.5 Security tab

1. **Set the security level of your system's infrastructure**

    - Security level: Select **Recommended security settings** in this tutorial.

2. Click **Next: Advanced**.

### 4.6 Advanced tab

1. **Create workload and infrastructure volumes**

    - Volumes: Select **Create one workload volume and storage path per machine, and one required infrastructure volume per system (Recommended)** in this tutorial.

2. Click **Next: Tags**.

### 4.7 Tags tab

Leave default for this tutorial. Click **Next: Validation**.

### 4.8 Validation tab

1. **Resource Creation**

    - The resource creation starts automatically when you open the Validation tab. It will take around 2 minutes.

2. **Validation progress**

    1. Click **Start validation** to start validation. The validation will take around 40 minutes.

3. Click **Next: Review + create**.

### 4.9 Review + create tab

1. Click **Create** to start the Azure Local instance deployment. Azure Local deployment will take around 3.5 hours. You can check progress on **Deployments** in the Azure Local resource.

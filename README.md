# Qualys IaC GitHub Action


## Description
Qualys IaC GitHub action is used to scan the Infrastructure-as-Code templates in your GitHub repository using Qualys CloudView (Cloud Security Assessment). It checks for security issues using the Qualys Cloud Infrastructure as Code Scan and displays the failed checks as pipeline annotations.

Note: Qualys IaC GitHub action supports below file formats for scanning.
* Terraform supported extensions: `.tf`, `.json`
* CloudFormation supported extensions: `.template`, `.yml`, `.yaml`


## How to use the Qualys IaC GitHub Action

1. Visit [GitHub configuration a workflow](https://help.github.com/en/actions/configuring-and-managing-workflows/configuring-a-workflow) to enable Github Action in your repository.
2. Subscribe to Qualys CloudView and obtain Qualys credentials.
3. Create GitHub Secrets for Qualys URL and authentication credentials.
   - For **Basic Authentication**: Create secrets for `URL`, `UNAME`, and `PASS`.
   - For **OIDC Authentication**: Create secrets for `URL`, `CLIENTID`, and `CLIENTSECRET`.
   - For **IDP Authentication**: Create secrets for `URL`, `CLIENTID`, `CLIENTSECRET`, and `TOKEN_URL`.

Refer to [Encrypted secrets](https://docs.github.com/en/actions/reference/encrypted-secrets) for more details on how to setup secrets.
4. Configure your workflow. In the actions section use `Qualys/github_action_qiac@main`
Note: the `actions/checkout` step is required to run before the scan action, otherwise the action does not have access to the IaC files to be scanned.
5. Optionally, supply parameters to customize GitHub action behaviour.

## Usage Examples

### Scan IaC in your repository on push event
Note: In case of `push` event, the scan scope will be limited to the changed or newly added files only. This is to avoid the unnecessary scanning of files which are not part of this push event.
```yaml
name: Qualys IAC Scan 
on:
  push:
    branches:
      - main
jobs:
    Qualys_iac_scan:
        runs-on: ubuntu-latest
        name: Qualys IaC Scan
        steps:
          - name: Checkout
            uses: actions/checkout@v5 
            with:
                fetch-depth: 0
    
          - name: Qualys IAC scan action step
            uses: Qualys/github_action_qiac@main
            id: qiac
            env:
                URL: ${{ secrets.URL }}
                UNAME: ${{ secrets.USERNAME }}
                PASS: ${{ secrets.PASSWORD }}
```

### Scan IaC in your repository on pull request event
Note: In case of `pull request` event, the scope of scan will be limited to the files included in the pull request only. This is to avoid the unnecessary scanning of files which are not part of this pull request.
```yaml
name: Qualys IAC Scan 
on:
  pull_request:
    branches:
      - main 
jobs:
    Qualys_iac_scan:
        runs-on: ubuntu-latest
        name: Qualys IaC Scan
        steps:
          - name: Checkout
            uses: actions/checkout@v5 
            with:
                fetch-depth: 0
    
          - name: Qualys IAC scan action step
            uses: Qualys/github_action_qiac@main
            id: qiac
            env:
                URL: ${{ secrets.URL }}
                UNAME: ${{ secrets.USERNAME }}
                PASS: ${{ secrets.PASSWORD }}
```

### Scan IaC in your repository on scheduled event
Note: In case of `scheduled` event, the path given in `directory` input will be scanned. In case the path is not given, the **entire repository** will be scanned.
```yaml
name: Qualys IAC Scan 
on:
  schedule:
    - cron:  '*/5 * * * *'
jobs:
    Qualys_iac_scan:
        runs-on: ubuntu-latest
        name: Qualys IaC Scan
        steps:
          - name: Checkout
            uses: actions/checkout@v5 
            with:
                fetch-depth: 0
    
          - name: Qualys IAC scan action step
            uses: Qualys/github_action_qiac@main
            id: qiac
            env:
                URL: ${{ secrets.URL }}
                UNAME: ${{ secrets.USERNAME }}
                PASS: ${{ secrets.PASSWORD }}
            with:
              directory: 'path of directory to scan (optional)'
```

### Scan IaC in your repository on manual trigger
Note: In case of `workflow_dispatch` event or manual trigger, the path given in `directory` input will be scanned. In case the path is not given, the `entire repository` will be scanned.
```yaml
name: Qualys IAC Scan 
on: workflow_dispatch
jobs:
    Qualys_iac_scan:
        runs-on: ubuntu-latest
        name: Qualys IaC Scan
        steps:
          - name: Checkout
            uses: actions/checkout@v5 
            with:
                fetch-depth: 0
    
          - name: Qualys IAC scan action step
            uses: Qualys/github_action_qiac@main
            id: qiac
            env:
                URL: ${{ secrets.URL }}
                UNAME: ${{ secrets.USERNAME }}
                PASS: ${{ secrets.PASSWORD }}
            with:
              directory: 'path of directory to scan (optional)'
```

### Scan IaC in your repository on push/pull request/scheduled event with the step of uploading SARIF file on GitHub.
Note: Upload SARIF file Step will upload your scan report on GitHub and it will show all security alerts(if any) under **Security -> Code scanning alerts** tab.

The upload job needs `security-events: write` to submit results. For private repositories, enable GitHub Code Security and also add `actions: read` to the job permissions. [GitHub SARIF upload requirements](https://docs.github.com/en/code-security/how-tos/find-and-fix-code-vulnerabilities/integrate-with-existing-tools/upload-sarif-file)
```yaml
name: Qualys IAC Scan 
on:
  push:
    branches:
      - main
  pull_request:
    branches:
      - main 
  schedule:
    - cron:  '*/5 * * * *'
jobs:
    Qualys_iac_scan:
        runs-on: ubuntu-latest
        name: Qualys IaC Scan
        permissions:
            contents: read
            security-events: write
        steps:
          - name: Checkout
            uses: actions/checkout@v5 
            with:
                fetch-depth: 0
    
          - name: Qualys IAC scan action step
            uses: Qualys/github_action_qiac@main
            id: qiac
            env:
                URL: ${{ secrets.URL }}
                UNAME: ${{ secrets.USERNAME }}
                PASS: ${{ secrets.PASSWORD }}
            with:
              directory: 'path of directory to scan (optional)'
          
          - name: Upload SARIF file
            uses: github/codeql-action/upload-sarif@v4
            if: always() 
            with:
                 sarif_file: response.sarif

```

## Prerequisites for Qualys IaC GithHub Action
1. Valid Qualys Credentials and subscription of Qualys CloudView module.
2. Use of `actions/checkout@v5` with ` fetch-depth: 0` before calling Qualys IaC GitHub action.
3. Authentication credentials to be added in `secrets` and provided as `environment variables` to the Qualys IaC GitHub action:
   - For **Basic Authentication**: `URL`, `UNAME`, `PASS`
   - For **OIDC Authentication**: `URL`, `CLIENTID`, `CLIENTSECRET`, and set `AUTHTYPE` to `OIDC`
   - For **IDP Authentication**: `URL`, `CLIENTID`, `CLIENTSECRET`, `TOKEN_URL`, and set `AUTHTYPE` to `IDP`
4. Self-hosted runners must use a Linux operating system and have Docker installed to run this action.

## Optional environment variable
| Parameter  | Description | Required | Default Value | Parameter Type |
| -----------| -------------------------------------------------------------------------------------------------------- | ------------- | ------------- | ------------- |
| AUTHTYPE | Authentication type. Set to `OIDC` for OIDC authentication or `IDP` for IDP authentication. If not set or any other value, basic authentication (username/password) is used. | No | (empty) | Variable |
| CLIENTID | Qualys Client ID for OIDC/IDP authentication. Required when `AUTHTYPE` is set to `OIDC` or `IDP`. | Conditional | - | Variable |
| CLIENTSECRET | Qualys Client Secret for OIDC/IDP authentication. Required when `AUTHTYPE` is set to `OIDC` or `IDP`. | Conditional | - | Variable |
| TOKEN_URL | Token URL for IDP authentication. Required when `AUTHTYPE` is set to `IDP`. | Conditional | - | Variable |
| SCOPE | Scope for IDP authentication. Optional, used when `AUTHTYPE` is set to `IDP`. | No | - | Variable |
| AUDIENCE | Audience for IDP authentication. Optional, used when `AUTHTYPE` is set to `IDP`. | No | - | Variable |
| failBuild | This parameter enables marking the workflow as failed or successful based on user input.<br> <b>Parameter Behavior:</b><br><ol><li><b>true -</b><ul><li>If the control check fails → the workflow will be marked as Failed</li><li>If the control check passes → the workflow will be marked as Passed</li></ul></li><li><b>false -</b><ul><li>The workflow will always be marked as Passed, regardless of whether the control check passes or fails.</li></ul></li></ol>  | No | true | Variable |

### Example - `failBuild` set to `false`
```yaml
name: Qualys IAC Scan 
on:
  push:
    branches:
      - main
jobs:
    Qualys_iac_scan:
        runs-on: ubuntu-latest
        name: Qualys IaC Scan
        steps:
          - name: Checkout
            uses: actions/checkout@v5 
            with:
                fetch-depth: 0
    
          - name: Qualys IAC scan action step
            uses: Qualys/github_action_qiac@main
            id: qiac
            env:
                URL: ${{ secrets.URL }}
                UNAME: ${{ secrets.UNAME }}
                PASS: ${{ secrets.PASS }}
                failBuild: false
```

### Example - OIDC Authentication
```yaml
name: Qualys IAC Scan 
on:
  push:
    branches:
      - main
jobs:
    Qualys_iac_scan:
        runs-on: ubuntu-latest
        name: Qualys IaC Scan
        steps:
          - name: Checkout
            uses: actions/checkout@v5 
            with:
                fetch-depth: 0
    
          - name: Qualys IAC scan action step
            uses: Qualys/github_action_qiac@main
            id: qiac
            env:
                URL: ${{ secrets.URL }}
                AUTHTYPE: OIDC
                CLIENTID: ${{ secrets.CLIENTID }}
                CLIENTSECRET: ${{ secrets.CLIENTSECRET }}
```

### Example - IDP Authentication
```yaml
name: Qualys IAC Scan 
on:
  push:
    branches:
      - main
jobs:
    Qualys_iac_scan:
        runs-on: ubuntu-latest
        name: Qualys IaC Scan
        steps:
          - name: Checkout
            uses: actions/checkout@v5 
            with:
                fetch-depth: 0
    
          - name: Qualys IAC scan action step
            uses: Qualys/github_action_qiac@main
            id: qiac
            env:
                URL: ${{ secrets.URL }}
                AUTHTYPE: IDP
                CLIENTID: ${{ secrets.CLIENTID }}
                CLIENTSECRET: ${{ secrets.CLIENTSECRET }}
                TOKEN_URL: ${{ secrets.TOKEN_URL }}
                SCOPE: ${{ secrets.SCOPE }}
                AUDIENCE: ${{ secrets.AUDIENCE }}
```

## GitHub action Parameters

| Parameter  | Description | Required | Default | Type |
| -----------| -------------------------------------------------------------------------------------------------------- | ------------- | ------------- | ------------- |
| directory | IaC root directory to scan.  If not provided then entire repository will be scanned in case of manual or scheduled action trigger  | No | "." | Input parameter |

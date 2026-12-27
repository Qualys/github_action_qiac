#!/bin/sh -l

SCANFOLDER=$1
SOURCE_UUID="8c0ac08e-60ad-4a8a-9571-a2c56514b61a"
SCANID_STR="Scan launched successfully. Scan ID: "
if [ -z "${URL}" ]; then
  echo "[ERROR] Please set your Qualys Server URL in URL environment variable."
  exit 1
fi

AUTHTYPE_UPPER=$(echo "$AUTHTYPE" | tr '[:lower:]' '[:upper:]')

if [ "$AUTHTYPE_UPPER" = "OIDC" ] || [ "$AUTHTYPE_UPPER" = "IDP" ]; then
  if [ -z "${CLIENTID}" ]; then
    echo "[ERROR] Please set your Qualys Client ID in CLIENTID environment variable."
    exit 1
  fi
  if [ -z "${CLIENTSECRET}" ]; then
    echo "[ERROR] Please set your Qualys Client Secret in CLIENTSECRET environment variable."
    exit 1
  fi
  if [ "$AUTHTYPE_UPPER" = "IDP" ] && [ -z "${TOKEN_URL}" ]; then
    echo "[ERROR] Please set your Token URL in TOKEN_URL environment variable for IDP authentication."
    exit 1
  fi
  UNAME=$CLIENTID
  PASS=$CLIENTSECRET
  echo "[INFO] URL: ${URL}"
  echo "[INFO] CLIENTID: ${CLIENTID}"
else
  if [ -z "${UNAME}" ]; then
    echo "[ERROR] Please set your Qualys Username in UNAME environment variable."
    exit 1
  fi
  if [ -z "${PASS}" ]; then
    echo "[ERROR] Please set your Qualys Password in PASS environment variable."
    exit 1
  fi
  echo "[INFO] URL: ${URL}"
  echo "[INFO] UNAME: ${UNAME}"
fi
echo "[INFO] GITHUB_REF: ${GITHUB_REF}"
echo "[INFO] GITHUB_REPOSITORY: ${GITHUB_REPOSITORY}"

git config --global --add safe.directory "$GITHUB_WORKSPACE"

echo "Action triggered by $GITHUB_EVENT_NAME event"

if [ "$GITHUB_EVENT_NAME" = "push" ] || [ "$GITHUB_EVENT_NAME" = "pull_request" ]
then
    diff_base=HEAD^
    if [ "$GITHUB_EVENT_NAME" = "push" ] && [ -n "$GITHUB_EVENT_PATH" ]; then
        checked_out_commit=$(git rev-parse HEAD) || exit 1
        diff_base=$(python - "$GITHUB_EVENT_PATH" "$checked_out_commit" <<'PYTHON'
import json
import re
import sys

try:
    with open(sys.argv[1], encoding="utf-8") as event_file:
        event = json.load(event_file)
    before = event["before"]
    if not isinstance(before, str) or not re.fullmatch(r"[0-9a-f]{40}", before):
        raise ValueError("invalid previous tip")
    if event["after"] != sys.argv[2]:
        raise ValueError("checkout does not match pushed commit")
except (OSError, TypeError, KeyError, ValueError):
    sys.exit("[ERROR] Cannot read the push range. Check that the checkout matches the pushed commit.")

# A new ref has no previous tip, so retain the last-commit comparison.
print("HEAD^" if before == "0" * 40 else before)
PYTHON
        ) || exit 1
    fi

    if ! changed_files=$(git diff --name-only --diff-filter=ACMRT "$diff_base" HEAD --); then
        echo "[ERROR] Cannot determine changed files. Use fetch-depth: 0 and ensure the comparison commit is available." >&2
        exit 1
    fi
    if [ -z "$changed_files" ]; then
        echo "There are no files/folders to scan."
        echo "{\"version\": \"2.1.0\",\"runs\": [{\"tool\": {\"driver\": {\"name\": \"QualysIaCSecurity\",\"organization\": \"Qualys\"}},\"results\": []}]}" > response.sarif
        exit 0
    else
        echo "From the below files, Only the files with extensions supported by IaC module are included in the scan."
        printf '%s\n' "$changed_files"
        foldername="qiacscanfolder_$(date +%Y%m%d%H%M%S)"
        mkdir "$foldername" || exit 1
        printf '%s\n' "$changed_files" | while IFS= read -r file; do
            cp --parents -- "$file" "$foldername" || exit 1
        done || exit 1
        SCANFOLDER="$foldername"
    fi
else
    if [ "$SCANFOLDER" = "." ]
    then 
        echo "Scanning entire repository."
    else
        echo "Scan Directory Path is - $SCANFOLDER"
    fi
fi
 #Calling Iac CLI
 echo "[INFO] Scanning Started at - $(date +"%Y-%m-%d %H:%M:%S")"
 if [ "$AUTHTYPE_UPPER" = "OIDC" ]; then
    echo "[INFO] AUTHTYPE: OIDC"
    qiac scan -a $URL -u $UNAME -p $PASS -d $SCANFOLDER -m json -n GitHubActionScan --branch $GITHUB_REF --gitrepo $GITHUB_REPOSITORY --source $SOURCE_UUID -at OIDC > /result.json
 elif [ "$AUTHTYPE_UPPER" = "IDP" ]; then
    echo "[INFO] AUTHTYPE: IDP"
    qiac scan -a $URL -u $UNAME -p $PASS -d $SCANFOLDER -m json -n GitHubActionScan --branch $GITHUB_REF --gitrepo $GITHUB_REPOSITORY --source $SOURCE_UUID -at IDP --token_url "$TOKEN_URL" --scope "$SCOPE" --audience "$AUDIENCE" > /result.json
 else
    echo "[INFO] AUTHTYPE: BASICAUTH"
    qiac scan -a $URL -u $UNAME -p $PASS -d $SCANFOLDER -m json -n GitHubActionScan --branch $GITHUB_REF --gitrepo $GITHUB_REPOSITORY --source $SOURCE_UUID > /result.json
 fi
 SCAN_RC=$?
 if [ $SCAN_RC -ne 0 ] && [ $SCAN_RC -ne 2 ]; then
    exit 1
 fi

 LEN=${#SCANID_STR}
 let "LEN+=1"
 SCAN_ID="$(grep "$SCANID_STR" /result.json  | cut -c $LEN-)"
 
 if [[ ! -z "$SCAN_ID" ]]
 then
    echo "[INFO] Scan ID:" $SCAN_ID
    if [ "$AUTHTYPE_UPPER" = "OIDC" ]; then
       qiac getresult -a $URL -u $UNAME -p $PASS -i $SCAN_ID -m SARIF -s -at OIDC > /raw_result.sarif
    elif [ "$AUTHTYPE_UPPER" = "IDP" ]; then
       qiac getresult -a $URL -u $UNAME -p $PASS -i $SCAN_ID -m SARIF -s -at IDP --token_url "$TOKEN_URL" --scope "$SCOPE" --audience "$AUDIENCE" > /raw_result.sarif
    else
       qiac getresult -a $URL -u $UNAME -p $PASS -i $SCAN_ID -m SARIF -s > /raw_result.sarif
    fi
 fi
 
 if [ -f scan_response_*.sarif ]; then
     mv scan_response_*.sarif response.sarif
     chmod 755 response.sarif
 else
    # Adding empty SARIF response in response.sarif file.
    # This issue is from github/codeql-action/upload-sarif@v1 side. 
    # Issue link: https://github.com/psalm/psalm-github-actions/issues/23
    # This issue is an open state when this issue is resolved from the GitHub side we will remove below code line. Same for line no 13.
    echo "{\"version\": \"2.1.0\",\"runs\": [{\"tool\": {\"driver\": {\"name\": \"QualysIaCSecurity\",\"organization\": \"Qualys\"}},\"results\": []}]}" > response.sarif
 fi

 echo "[INFO] Scanning Completed at - $(date +"%Y-%m-%d %H:%M:%S")"
 #process result for annotation
 echo " "
 echo "SCAN RESULT"
 cd /
 #cat result.json
 python resultParser.py result.json

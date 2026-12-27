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
    SCANFOLDER=$(python3 - "$GITHUB_EVENT_NAME" "$GITHUB_EVENT_PATH" <<'PYTHON'
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile

base = "HEAD^"
if sys.argv[1] == "push":
    try:
        with open(sys.argv[2], encoding="utf-8") as event_file:
            event = json.load(event_file)
    except (OSError, ValueError):
        sys.exit("[ERROR] Cannot read the push event. Check GITHUB_EVENT_PATH.")

    if not isinstance(event, dict) or any(
        not isinstance(event.get(key), str) or not re.fullmatch(r"[0-9a-f]{40}", event[key])
        for key in ("before", "after")
    ):
        sys.exit("[ERROR] The push event must contain valid before and after commit IDs.")

    zero_id = "0" * 40
    if event["after"] == zero_id:
        sys.exit(0)  # A deleted ref has no new files to scan.
    try:
        checked_out_commit = subprocess.check_output(["git", "rev-parse", "HEAD"], text=True).strip()
        pushed_commit = subprocess.check_output(
            ["git", "rev-parse", "--verify", event["after"] + "^{commit}"], text=True
        ).strip()
    except subprocess.CalledProcessError:
        sys.exit("[ERROR] Cannot resolve the pushed commit. Check out the pushed revision.")
    if pushed_commit != checked_out_commit:
        sys.exit("[ERROR] The checkout does not match the pushed commit.")
    if event["before"] != zero_id:
        base = event["before"]

try:
    records = subprocess.check_output(
        ["git", "diff", "--raw", "-z", "--no-renames", "--diff-filter=AMT", base, "HEAD", "--"]
    )
except subprocess.CalledProcessError:
    sys.exit("[ERROR] Cannot determine changed files. Use fetch-depth: 0 and ensure the comparison commit is available.")

workspace = Path.cwd().resolve()
regular_modes = (b"100644", b"100755")
files = []
entries = iter(records.split(b"\0"))
for metadata, raw_path in zip(entries, entries):
    mode = metadata.split()[1]
    source = Path(os.fsdecode(raw_path))
    if mode == b"120000":
        if not source.is_file():
            continue
        resolved = source.resolve()
        if not resolved.is_relative_to(workspace):
            continue
        # A link may stage a tracked file, but never local checkout metadata or generated files.
        tracked = subprocess.check_output(
            ["git", "--literal-pathspecs", "ls-tree", "-z", "HEAD", "--", str(resolved.relative_to(workspace))]
        )
        if tracked.split(b" ", 1)[0] not in regular_modes:
            continue
    elif mode in regular_modes:
        resolved = source.resolve()
        if resolved != workspace / source:
            sys.exit(f"[ERROR] Changed file {str(source)!r} no longer matches its checkout path.")
    else:
        continue  # The scanner stages files, not submodule directories.
    files.append((source, resolved))

if files:
    staging = Path(tempfile.mkdtemp(prefix="qiacscanfolder_", dir=workspace))
    try:
        print("The following changed files were staged for scanning:", file=sys.stderr)
        for source, resolved in files:
            destination = staging / source
            destination.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy(resolved, destination)
            print(f"  {str(source)!r}", file=sys.stderr)
    except OSError:
        shutil.rmtree(staging, ignore_errors=True)
        sys.exit(f"[ERROR] Cannot stage changed file {str(source)!r}.")
    print(staging.name)
PYTHON
    ) || exit 1
    if [ -z "$SCANFOLDER" ]; then
        echo "There are no files/folders to scan."
        echo "{\"version\": \"2.1.0\",\"runs\": [{\"tool\": {\"driver\": {\"name\": \"QualysIaCSecurity\",\"organization\": \"Qualys\"}},\"results\": []}]}" > response.sarif
        exit 0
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

# Rendered by services/telemetry/entrypoint.sh when FLEET_URL is empty.
# Fleet enrollment does not use this file. The same rules are copied in
# docs/telemetry-proof.md for the agent policy in Elastic Cloud.
# Placeholders: __ELASTICSEARCH_HOSTS__ and, when set, an api_key line.
# Auditd Manager is the primary input. Elastic Defend is not enabled.
# socket_type is unicast. The M1 Fleet policy needed that to receive events.
# openat is limited to credential paths. execve and connect stay broad.

outputs:
  default:
    type: elasticsearch
    hosts:
      - __ELASTICSEARCH_HOSTS__

inputs:
  - id: lab-auditd-manager
    type: audit/auditd
    data_stream.namespace: default
    use_output: default
    streams:
      - id: lab-auditd-manager-stream
        data_stream:
          dataset: auditd_manager.auditd
          type: logs
        condition: ${host.platform} == 'linux'
        include_raw_message: true
        socket_type: unicast
        immutable: false
        resolve_ids: true
        failure_mode: silent
        backlog_limit: 8192
        rate_limit: 0
        include_warnings: false
        backpressure_strategy: auto
        audit_rules: |
          -a always,exit -F arch=b64 -S execve,execveat -k lab_exec
          -a always,exit -F arch=b64 -S exit_group -k lab_exec
          -a always,exit -F arch=b64 -S connect -k lab_connect
          -a always,exit -F arch=b64 -S openat,openat2 -F path=/opt/lab-home/.npmrc -k lab_cred
          -a always,exit -F arch=b64 -S openat,openat2 -F dir=/opt/lab-home/.ssh -k lab_cred
          -a always,exit -F arch=b64 -S openat,openat2 -F path=/opt/lab-home/.aws/credentials -k lab_cred
          -a always,exit -F arch=b64 -S openat,openat2 -F path=/opt/lab-home/.git-credentials -k lab_cred
          -a always,exit -F arch=b64 -S openat,openat2 -F path=/opt/lab-home/.env -k lab_cred
          -a always,exit -F arch=b64 -S openat,openat2 -F dir=/opt/lab-home/.config/gh -k lab_cred
          -a always,exit -F arch=b64 -S openat,openat2 -F path=/root/.npmrc -k lab_cred
          -a always,exit -F arch=b64 -S openat,openat2 -F dir=/root/.ssh -k lab_cred
          -a always,exit -F arch=b64 -S openat,openat2 -F path=/root/.aws/credentials -k lab_cred
          -a always,exit -F arch=b64 -S openat,openat2 -F path=/root/.git-credentials -k lab_cred
          -a always,exit -F arch=b64 -S openat,openat2 -F path=/root/.env -k lab_cred
          -a always,exit -F arch=b64 -S openat,openat2 -F dir=/root/.config/gh -k lab_cred
          -a always,exit -F arch=b64 -S openat,openat2 -F path=/workspace/.env -k lab_cred
        tags:
          - auditd_manager-auditd
        processors:
          - add_session_metadata:
              backend: "auto"
          - add_docker_metadata: ~

*** Settings ***
Library    SSHLibrary
Resource    ddclient.resource

*** Test Cases ***
Record the instance before the backup
    ${config} =    Get configuration
    ${config} =    Strip the status    ${config}
    Set Suite Variable    ${config_before}    ${config}
    ${hosts} =    Read state file    hosts.json
    Set Suite Variable    ${hosts_before}    ${hosts}
    ${output} =    Execute Command    runagent -m ${module_id} sha256sum password.env
    Set Suite Variable    ${secrets_sum}    ${output.split()}[0]
    ${uuid} =    Execute Command    runagent -m ${module_id} printenv MODULE_UUID
    Set Suite Variable    ${module_uuid}    ${uuid.strip()}
    ${node} =    Execute Command    runagent -m ${module_id} printenv NODE_ID
    Set Suite Variable    ${module_node}    ${node.strip()}
    Set Suite Variable    ${old_module_id}    ${module_id}

Use the node local backup repository
    # A repository URL must be unique: reuse the node's one if it exists
    ${ip} =    Execute Command    redis-cli hget node/${module_node}/vpn ip_address
    ${url} =    Set Variable    webdav:http://${ip.strip()}:4694
    ${output} =    Execute Command    api-cli run cluster/list-backup-repositories --data '{}'
    ${repos} =    Evaluate    json.loads($output)    modules=json
    ${found} =    Evaluate    [r["id"] for r in $repos["repositories"] if r["url"] == "${url}"]
    IF    ${found}
        Set Suite Variable    ${repository}    ${found}[0]
        Set Suite Variable    ${repository_created}    ${FALSE}
    ELSE
        ${output} =    Execute Command
        ...    api-cli run cluster/add-backup-repository --data '{"provider":"cluster","name":"ddclient-test","url":"${url}","password":"","parameters":{}}'
        ${out} =    Evaluate    json.loads($output)    modules=json
        Set Suite Variable    ${repository}    ${out}[id]
        Set Suite Variable    ${repository_created}    ${TRUE}
    END

Back up ddclient
    # run-backup skips a disabled backup, so enable it on a far schedule
    ${output}  ${rc} =    Execute Command
    ...    api-cli run cluster/add-backup --data '{"name":"ddclient-test","instances":["${module_id}"],"repository":"${repository}","schedule":"*-12-31 03:17:00","retention":1,"enabled":true}'
    ...    return_rc=True
    Should Be Equal As Integers    ${rc}  0
    Set Suite Variable    ${backup_id}    ${output.strip()}
    ${rc} =    Execute Command    api-cli run cluster/run-backup --data '{"id":${backup_id}}'
    ...    return_rc=True  return_stdout=False
    Should Be Equal As Integers    ${rc}  0
    ${output} =    Execute Command
    ...    api-cli run cluster/read-backup-snapshots --data '{"repository":"${repository}","path":"ddclient/${module_uuid}"}'
    ${snapshots} =    Evaluate    json.loads($output)    modules=json
    Should Not Be Empty    ${snapshots}
    Set Suite Variable    ${snapshot}    ${snapshots}[-1][id]

Restore ddclient in place
    ${output}  ${rc} =    Execute Command
    ...    api-cli run cluster/restore-module --data '{"repository":"${repository}","path":"ddclient/${module_uuid}","snapshot":"${snapshot}","node":${module_node},"replace":true}'
    ...    return_rc=True
    Should Be Equal As Integers    ${rc}  0
    ${out} =    Evaluate    json.loads($output)    modules=json
    Should Not Be Equal    ${out}[module_id]    ${old_module_id}
    Set Global Variable    ${module_id}    ${out}[module_id]
    ${rc} =    Execute Command    runagent -m ${old_module_id} true
    ...    return_rc=True    return_stdout=False
    Should Not Be Equal As Integers    ${rc}    0    ${old_module_id} must be gone after a replace

Check if the hosts and settings survive the restore
    ${config} =    Get configuration
    ${config} =    Strip the status    ${config}
    Should Be Equal    ${config}    ${config_before}
    ${hosts} =    Read state file    hosts.json
    Should Be Equal    ${hosts}    ${hosts_before}
    ${output} =    Execute Command    runagent -m ${module_id} sha256sum password.env
    Should Be Equal    ${output.split()}[0]    ${secrets_sum}
    ${mode} =    Execute Command    runagent -m ${module_id} stat -c %a password.env
    Should Be Equal    ${mode.strip()}    600
    Wait Until Keyword Succeeds    60s    2s    Container configuration should carry    password_env=DDCLIENT_PASSWORD_${HOST_KEY}
    ${rc} =    Execute Command
    ...    runagent -m ${module_id} systemctl --user is-active ddclient.service ddclient-app.service
    ...    return_rc=True  return_stdout=False
    Should Be Equal As Integers    ${rc}  0

Remove the test backup
    Execute Command    api-cli run cluster/remove-backup --data '{"id":${backup_id}}'
    IF    ${repository_created}
        Execute Command    api-cli run cluster/remove-backup-repository --data '{"id":"${repository}"}'
    END

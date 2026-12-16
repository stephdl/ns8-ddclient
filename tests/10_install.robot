*** Settings ***
Library    SSHLibrary
Resource    ddclient.resource

*** Test Cases ***
Check if ddclient is installed correctly
    # The update scenario starts from the release published in the forge,
    # and moves it to the image under test once it holds a host
    IF    '${SCENARIO}' == 'update'
        ${rc} =    Execute Command
        ...    api-cli run add-repository --data '{"name":"stephdl","url":"${FORGE_URL}","status":true}'
        ...    return_rc=True  return_stdout=False
        Should Be Equal As Integers    ${rc}  0
        ${image} =    Set Variable    ddclient
    ELSE
        ${image} =    Set Variable    ${IMAGE_URL}
    END
    ${output}  ${rc} =    Execute Command    add-module ${image} 1
    ...    return_rc=True
    Should Be Equal As Integers    ${rc}  0
    &{output} =    Evaluate    ${output}
    Set Global Variable    ${module_id}    ${output.module_id}

Configure the stable release
    Skip If    '${SCENARIO}' != 'update'    scenario is ${SCENARIO}, nothing to update
    # The stable release is 2.x: the 1.x migration is covered by 30_update_hooks
    ${rc} =    Execute Command
    ...    api-cli run module/${module_id}/configure-module --data '{"ddclient_daemon":"600","ddclient_ip_source":"web"}'
    ...    return_rc=True  return_stdout=False
    Should Be Equal As Integers    ${rc}  0
    ${rc} =    Execute Command
    ...    api-cli run module/${module_id}/add-host --data '{"host":"${OLD_HOST}","server":"${NO_SERVER}","login":"${TEST_LOGIN}","password":"${TEST_PASSWORD}","protocol":"dyndns2","ipv6":true}'
    ...    return_rc=True  return_stdout=False
    Should Be Equal As Integers    ${rc}  0

Update ddclient to the image under test
    Skip If    '${SCENARIO}' != 'update'    scenario is ${SCENARIO}, nothing to update
    ${rc} =    Execute Command
    ...    api-cli run update-module --data '{"force":true,"module_url":"${IMAGE_URL}","instances":["${module_id}"]}'
    ...    return_rc=True  return_stdout=False
    Should Be Equal As Integers    ${rc}  0
    ${image} =    Execute Command    runagent -m ${module_id} printenv IMAGE_URL
    Should Be Equal    ${image.strip()}    ${IMAGE_URL}

Check if the stable setup is kept on update
    Skip If    '${SCENARIO}' != 'update'    scenario is ${SCENARIO}, nothing to update
    ${config} =    Get configuration
    Should Be Equal    ${config}[ddclient_daemon]       600
    Should Be Equal    ${config}[ddclient_ip_source]    web
    Length Should Be    ${config}[hosts]    1
    ${entry} =    Set Variable    ${config}[hosts][0]
    Should Be Equal    ${entry}[host]        ${OLD_HOST}
    Should Be Equal    ${entry}[server]      ${NO_SERVER}
    Should Be Equal    ${entry}[login]       ${TEST_LOGIN}
    Should Be Equal    ${entry}[protocol]    dyndns2
    Should Be True     ${entry}[ipv6]
    Should Be Equal    ${entry}[stored_secrets]    ${{["password"]}}
    Should Be Equal    ${entry}[entry_error]    ${None}
    ${key} =    Evaluate    $entry["id"].upper()
    ${output} =    Read state file    password.env
    Should Contain    ${output}    DDCLIENT_PASSWORD_${key}=${TEST_PASSWORD}
    Should Not Match Regexp    ${output}    (?m)^DDCLIENT_PASSWORD=
    ${output} =    Read state file    environment
    Should Not Contain    ${output}    DDCLIENT_HOST=
    Wait Until Keyword Succeeds    60s    2s    Container configuration should carry    password_env=DDCLIENT_PASSWORD_${key}
    ${rc} =    Execute Command
    ...    runagent -m ${module_id} systemctl --user is-active ddclient.service ddclient-app.service
    ...    return_rc=True  return_stdout=False
    Should Be Equal As Integers    ${rc}  0
    # The cases below expect an empty host list, as on a new instance
    ${rc} =    Execute Command
    ...    api-cli run module/${module_id}/remove-host --data '{"id":"${entry}[id]"}'
    ...    return_rc=True  return_stdout=False
    Should Be Equal As Integers    ${rc}  0

Check if the global settings can be configured
    ${rc} =    Execute Command
    ...    api-cli run module/${module_id}/configure-module --data '{"ddclient_daemon":"${TEST_DAEMON}"}'
    ...    return_rc=True  return_stdout=False
    Should Be Equal As Integers    ${rc}  0

Check if a host can be added
    ${output}  ${rc} =    Execute Command
    ...    api-cli run module/${module_id}/add-host --data '{"host":"${TEST_HOST}","protocol":"${TEST_PROTOCOL}","server":"${TEST_SERVER}","login":"${TEST_LOGIN}","password":"${TEST_PASSWORD}","ipv6":false}'
    ...    return_rc=True
    Should Be Equal As Integers    ${rc}  0
    ${result} =    Evaluate    json.loads($output)    modules=json
    Set Global Variable    ${host_id}    ${result}[id]
    ${upper} =    Evaluate    $host_id.upper()
    Set Global Variable    ${HOST_KEY}    ${upper}

Check if ddclient configuration reads back
    # No virtual host case: this module declares no traefik route, it only
    # talks to the dynamic DNS provider.
    ${config} =    Get configuration
    Should Be Equal    ${config}[ddclient_daemon]       ${TEST_DAEMON}
    Should Be Equal    ${config}[ddclient_ip_source]    web
    Should Be Equal    ${config}[ddclient_webv4]        api.ipify.org
    Length Should Be    ${config}[hosts]    1
    ${entry} =    Find host    ${config}    ${host_id}
    Should Be Equal    ${entry}[host]        ${TEST_HOST}
    Should Be Equal    ${entry}[server]      ${TEST_SERVER}
    Should Be Equal    ${entry}[login]       ${TEST_LOGIN}
    Should Be Equal    ${entry}[protocol]    ${TEST_PROTOCOL}
    Should Be Equal    ${entry}[stored_secrets]    ${{["password"]}}
    Should Be Equal    ${entry}[entry_error]    ${None}

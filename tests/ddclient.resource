*** Settings ***
Library    SSHLibrary

*** Variables ***
${CLUSTER_USER}     admin
${CLUSTER_PASSWORD}    Nethesis,1234
${TEST_HOST}        ddclient.ns8-ci.test
${TEST_SERVER}      members.dyndns.org
${TEST_LOGIN}       ns8-ci
${TEST_PASSWORD}    Nethesis,1234
${TEST_PROTOCOL}    dyndns2
${TEST_DAEMON}      300
${PB_HOST}          home.ns8-ci.test
${PB_ROOT}          ns8-ci.test
${PB_APIKEY}        pk1_ns8ci
${PB_SECRET}        sk1_ns8#ci
# .invalid never resolves: ddclient builds its request, then fails on DNS
# before anything reaches a provider
${NO_SERVER}        ddns.example.invalid
${TRICKY_PASSWORD}    pa#ss word
${TRICKY_APIKEY}    pk1_ns8 #ci
${SCENARIO}         install
${FORGE_URL}        https://forge.de-labrusse.fr/ns8/updates/
${OLD_HOST}         old.ns8-ci.test

*** Keywords ***
Login to cluster-admin
    New Page    https://${NODE_ADDR}/cluster-admin/
    Fill Text    text="Username"    ${CLUSTER_USER}
    Click    button >> text="Continue"
    Fill Text    text="Password"    ${CLUSTER_PASSWORD}
    Click    button >> text="Log in"
    Wait For Elements State    css=#main-content    visible    timeout=10s

Read state file
    [Arguments]    ${name}
    ${output}  ${rc} =    Execute Command
    ...    runagent -m ${module_id} bash -c 'cat $AGENT_STATE_DIR/${name}'
    ...    return_rc=True
    Should Be Equal As Integers    ${rc}  0
    RETURN    ${output}

Rendered configuration should carry
    [Arguments]    ${text}
    ${output} =    Read state file    config/ddclient.conf
    Should Contain    ${output}    ${text}

Rendered configuration should not carry
    [Arguments]    ${text}
    ${output} =    Read state file    config/ddclient.conf
    Should Not Contain    ${output}    ${text}

Container configuration should carry
    [Arguments]    ${text}
    ${output}  ${rc} =    Execute Command
    ...    runagent -m ${module_id} podman exec ddclient-app cat /config/ddclient.conf
    ...    return_rc=True
    Should Be Equal As Integers    ${rc}  0
    Should Contain    ${output}    ${text}

Get configuration
    ${output}  ${rc} =    Execute Command    api-cli run module/${module_id}/get-configuration --data '{}'
    ...    return_rc=True
    Should Be Equal As Integers    ${rc}  0
    ${config} =    Evaluate    json.loads($output)    modules=json
    RETURN    ${config}

Find host
    [Arguments]    ${config}    ${id}
    # Recent Robot Framework hides $var inside a comprehension: compare a
    # plain string instead
    ${entry} =    Evaluate    [h for h in $config["hosts"] if h["id"] == "${id}"][0]
    RETURN    ${entry}

Render in a scratch directory
    [Documentation]    Run the renderer alone, so ddclient is not restarted and
    ...                calls no provider. The host list uses ^ for the double
    ...                quote, which cannot be written inside bash -c '...'.
    [Arguments]    ${hosts}    ${secrets}=${EMPTY}    ${env}=${EMPTY}
    ${output}  ${rc} =    Execute Command
    ...    runagent -m ${module_id} bash -c 'cd $(mktemp -d) && printf %s "${hosts}" | tr "^" "\\042" > hosts.json && printf "${secrets}" > password.env && ${env} write-ddclient-conf && cat config/ddclient.conf && rm -rf "$PWD"'
    ...    return_rc=True
    Should Be Equal As Integers    ${rc}  0
    RETURN    ${output}

Replay update hooks
    [Documentation]    Run update hooks on a single host state in a scratch
    ...                state directory, then render it. runagent exports the
    ...                module environment: drop it, as on a 1.2.x instance. Return the environment,
    ...                hosts.json, password.env and ddclient.conf.
    [Arguments]    ${environment}    ${secrets}    @{hooks}
    ${steps} =    Evaluate    " && ".join("set -a && . ./environment && set +a && $AGENT_INSTALL_DIR/update-module.d/" + h for h in $hooks)
    ${output}  ${rc} =    Execute Command
    ...    runagent -m ${module_id} bash -c 'unset $(compgen -v DDCLIENT_) && export AGENT_STATE_DIR=$(mktemp -d) && cd $AGENT_STATE_DIR && printf "${secrets}" > password.env && printf "${environment}" > environment && ${steps} && set -a && . ./environment && set +a && write-ddclient-conf && cat environment hosts.json password.env config/ddclient.conf && rm -rf "$PWD"'
    ...    return_rc=True
    Should Be Equal As Integers    ${rc}  0
    RETURN    ${output}

Run ddclient once
    [Documentation]    Run one update pass for a host with the configuration the
    ...                module copied into the container, and return its debug
    ...                log. The address is fixed so the pass needs no IP discovery.
    [Arguments]    ${host}
    Wait Until Keyword Succeeds    60s    2s    Container configuration should carry    ${host}
    ${output} =    Execute Command
    ...    runagent -m ${module_id} podman exec ddclient-app sh -c 'sed -e "/^daemon=/d" -e "s/^usev4=.*/usev4=ipv4, ipv4=192.0.2.10/" /config/ddclient.conf > /tmp/t.conf && chmod 600 /tmp/t.conf && timeout 60 ddclient -foreground -force -debug -verbose -noquiet -file /tmp/t.conf -cache /tmp/t.cache -host ${host} 2>&1; rm -f /tmp/t.conf /tmp/t.cache'
    Should Not Contain    ${output}    unrecognized keyword
    Should Not Contain    ${output}    invalid value
    Should Not Contain    ${output}    not set for keyword
    RETURN    ${output}

Strip the status
    [Documentation]    Drop what ddclient last did from a configuration: the
    ...                cache volume is not part of the backup.
    [Arguments]    ${config}
    ${hosts} =    Evaluate    [{k: v for k, v in h.items() if k != "status"} for h in $config["hosts"]]
    ${stripped} =    Evaluate    {**$config, "hosts": $hosts}
    RETURN    ${stripped}

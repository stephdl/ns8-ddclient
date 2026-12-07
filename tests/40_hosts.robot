*** Settings ***
Library    SSHLibrary
Resource    ddclient.resource

*** Test Cases ***
Check if porkbun on a bare domain sets the root domain
    # Without root-domain, ddclient would split example.com into the record
    # "example" of the zone "com"
    ${output} =    Render in a scratch directory
    ...    [{^id^:^aaaa1111^,^host^:^${PB_ROOT}^,^protocol^:^porkbun^,^server^:^^,^login^:^^,^root_domain^:^^,^ipv6^:false}]
    ...    DDCLIENT_APIKEY_AAAA1111=${PB_APIKEY}\\nDDCLIENT_SECRETAPIKEY_AAAA1111=${PB_SECRET}\\n
    Should Contain    ${output}    root-domain=${PB_ROOT}, \\\n

Check if porkbun without its keys is refused
    ${output}  ${rc} =    Execute Command
    ...    api-cli run module/${module_id}/add-host --data '{"host":"${PB_HOST}","protocol":"porkbun","login":"${TEST_LOGIN}","password":"${TEST_PASSWORD}"}'
    ...    return_rc=True
    # Refused by the action step, not the schema: exit 3, not 10
    Should Be Equal As Integers    ${rc}  3
    Should Contain    ${output}    entry_required

Check if a protocol switch does not reuse the stored password
    # The dyndns2 password is stored: duckdns must get its own token
    ${output}  ${rc} =    Execute Command
    ...    api-cli run module/${module_id}/alter-host --data '{"id":"${host_id}","host":"ns8ci.duckdns.org","protocol":"duckdns"}'
    ...    return_rc=True
    Should Be Equal As Integers    ${rc}  3
    Should Contain    ${output}    entry_required

Check if a root domain outside the host is refused
    ${output}  ${rc} =    Execute Command
    ...    api-cli run module/${module_id}/add-host --data '{"host":"${PB_HOST}","protocol":"porkbun","apikey":"${PB_APIKEY}","secretapikey":"${PB_SECRET}","root_domain":"example.org"}'
    ...    return_rc=True
    Should Be Equal As Integers    ${rc}  3
    Should Contain    ${output}    entry_root_domain

Check if clearing a required field is refused
    # Same protocol as stored: the check must not depend on a switch
    ${output}  ${rc} =    Execute Command
    ...    api-cli run module/${module_id}/alter-host --data '{"id":"${host_id}","host":"${TEST_HOST}","protocol":"${TEST_PROTOCOL}","server":"${TEST_SERVER}","login":""}'
    ...    return_rc=True
    Should Be Equal As Integers    ${rc}  3
    Should Contain    ${output}    entry_required

Check if an incomplete host is refused
    # The agent exits 10 on a JSON Schema input validation failure
    ${errors}  ${rc} =    Execute Command
    ...    api-cli run module/${module_id}/add-host --data '{"host":"${TEST_HOST}"}'
    ...    return_rc=True
    Should Be Equal As Integers    ${rc}  10
    # A missing required field is reported on the whole object, and the field
    # name goes to stderr, which Execute Command does not return here
    Should Contain    ${errors}    (root)_required

Check if a host name used twice is refused
    # ddclient keys its configuration and cache by host name
    ${upper_host} =    Evaluate    $TEST_HOST.upper()
    ${output}  ${rc} =    Execute Command
    ...    api-cli run module/${module_id}/add-host --data '{"host":"${upper_host}","protocol":"duckdns","password":"token"}'
    ...    return_rc=True
    Should Be Equal As Integers    ${rc}  3
    Should Contain    ${output}    host_exists

Check if a change keeps the stored password
    ${rc} =    Execute Command
    ...    api-cli run module/${module_id}/alter-host --data '{"id":"${host_id}","host":"${TEST_HOST}","protocol":"${TEST_PROTOCOL}","server":"${TEST_SERVER}","login":"other-${TEST_LOGIN}","password":""}'
    ...    return_rc=True  return_stdout=False
    Should Be Equal As Integers    ${rc}  0
    ${output} =    Read state file    password.env
    Should Contain    ${output}    DDCLIENT_PASSWORD_${HOST_KEY}=${TEST_PASSWORD}\n
    Wait Until Keyword Succeeds    30s    2s    Rendered configuration should carry    login=other-${TEST_LOGIN}

Check if a second host is added
    ${output}  ${rc} =    Execute Command
    ...    api-cli run module/${module_id}/add-host --data '{"host":"second.${TEST_HOST}","protocol":"duckdns","server":"${NO_SERVER}","password":"token","ipv6":true}'
    ...    return_rc=True
    Should Be Equal As Integers    ${rc}  0
    ${result} =    Evaluate    json.loads($output)    modules=json
    Set Suite Variable    ${second_id}    ${result}[id]
    Wait Until Keyword Succeeds    30s    2s    Rendered configuration should carry    second.${TEST_HOST}
    Rendered configuration should carry    \n${TEST_HOST}\n
    ${config} =    Get configuration
    Length Should Be    ${config}[hosts]    2

Check if hosts added at the same time are all kept
    # NS8 runs module tasks in parallel: without a lock the last writer wins
    ${rc} =    Execute Command
    ...    bash -c 'for i in 1 2 3; do api-cli run module/${module_id}/add-host --data "{\\"host\\":\\"p$i.${TEST_HOST}\\",\\"protocol\\":\\"duckdns\\",\\"server\\":\\"${NO_SERVER}\\",\\"password\\":\\"token$i\\"}" >/dev/null & done; wait'
    ...    return_rc=True  return_stdout=False
    Should Be Equal As Integers    ${rc}  0
    ${config} =    Get configuration
    ${names} =    Evaluate    [h["host"] for h in $config["hosts"]]
    FOR    ${i}    IN    1    2    3
        Should Contain    ${names}    p${i}.${TEST_HOST}
        ${entry} =    Evaluate    [h for h in $config["hosts"] if h["host"] == "p${i}.${TEST_HOST}"][0]
        Should Be Equal    ${entry}[stored_secrets]    ${{["password"]}}
        Execute Command    api-cli run module/${module_id}/remove-host --data '{"id":"${entry}[id]"}'
    END

Check if the global settings are applied
    ${rc} =    Execute Command
    ...    api-cli run module/${module_id}/configure-module --data '{"ddclient_daemon":"600","ddclient_ip_source":"static","ddclient_staticv4":"192.0.2.20","ddclient_staticv6":""}'
    ...    return_rc=True  return_stdout=False
    Should Be Equal As Integers    ${rc}  0
    Wait Until Keyword Succeeds    30s    2s    Rendered configuration should carry    daemon=600
    Rendered configuration should carry    usev4=ipv4, ipv4=192.0.2.20
    # No static IPv6 address: the host that asks for IPv6 gets none
    Rendered configuration should not carry    usev6=

Check if a static source without address is refused
    ${output}  ${rc} =    Execute Command
    ...    api-cli run module/${module_id}/configure-module --data '{"ddclient_daemon":"300","ddclient_ip_source":"static","ddclient_staticv4":""}'
    ...    return_rc=True
    Should Be Equal As Integers    ${rc}  3
    Should Contain    ${output}    ddclient_staticv4

Check if the web source comes back
    ${rc} =    Execute Command
    ...    api-cli run module/${module_id}/configure-module --data '{"ddclient_daemon":"${TEST_DAEMON}","ddclient_ip_source":"web","ddclient_webv4":"","ddclient_webv6":""}'
    ...    return_rc=True  return_stdout=False
    Should Be Equal As Integers    ${rc}  0
    Wait Until Keyword Succeeds    30s    2s    Rendered configuration should carry    usev4=webv4, webv4=api.ipify.org
    Rendered configuration should carry    usev6=webv6, \\\nwebv6=api6.ipify.org, \\\nsecond.${TEST_HOST}

Check if a forced update reports the host status
    Wait Until Keyword Succeeds    60s    2s    Container configuration should carry    usev4=webv4
    ${output}  ${rc} =    Execute Command
    ...    api-cli run module/${module_id}/update-hosts --data '{}'
    ...    return_rc=True
    Should Be Equal As Integers    ${rc}  0
    ${result} =    Evaluate    json.loads($output)    modules=json
    ${second} =    Find host    ${result}    ${second_id}
    # .invalid never resolves, so the attempt fails
    Should Be Equal    ${second}[status][state]    failed
    Should Be Equal As Integers    ${second}[status][mtime]    0

Check if the host status survives a restart
    # The cache lives in a volume: a restart must not lose it
    ${rc} =    Execute Command
    ...    runagent -m ${module_id} systemctl --user restart ddclient.service ddclient-app.service
    ...    return_rc=True  return_stdout=False
    Should Be Equal As Integers    ${rc}  0
    ${config} =    Get configuration
    ${second} =    Find host    ${config}    ${second_id}
    Should Not Be Equal    ${second}[status]    ${None}

Check if a removed host leaves nothing behind
    ${rc} =    Execute Command
    ...    api-cli run module/${module_id}/remove-host --data '{"id":"${second_id}"}'
    ...    return_rc=True  return_stdout=False
    Should Be Equal As Integers    ${rc}  0
    ${second_key} =    Evaluate    $second_id.upper()
    ${output} =    Read state file    password.env
    Should Not Contain    ${output}    ${second_key}
    ${output} =    Read state file    hosts.json
    Should Not Contain    ${output}    second.${TEST_HOST}
    Wait Until Keyword Succeeds    30s    2s    Rendered configuration should not carry    second.${TEST_HOST}

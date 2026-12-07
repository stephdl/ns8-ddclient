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

*** Test Cases ***
Check if ddclient is installed correctly
    ${output}  ${rc} =    Execute Command    add-module ${IMAGE_URL} 1
    ...    return_rc=True
    Should Be Equal As Integers    ${rc}  0
    &{output} =    Evaluate    ${output}
    Set Suite Variable    ${module_id}    ${output.module_id}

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
    Set Suite Variable    ${host_id}    ${result}[id]
    ${upper} =    Evaluate    $host_id.upper()
    Set Suite Variable    ${HOST_KEY}    ${upper}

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

Check if the generated configuration carries the settings
    # write-ddclient-conf renders the file from ExecStartPre of ddclient-app,
    # so it lands when the restart reaches that unit, not when the task returns
    Wait Until Keyword Succeeds    30s    2s    Rendered configuration should carry    ${TEST_HOST}
    ${output} =    Read state file    config/ddclient.conf
    Should Contain    ${output}    daemon=${TEST_DAEMON}
    Should Contain    ${output}    usev4=webv4, webv4=api.ipify.org
    Should Contain    ${output}    server=${TEST_SERVER}
    Should Contain    ${output}    protocol=${TEST_PROTOCOL}
    Should Contain    ${output}    login=${TEST_LOGIN}
    Should Contain    ${output}    password_env=DDCLIENT_PASSWORD_${HOST_KEY}
    Should Not Contain    ${output}    usev6=

Check if the password stays out of the environment and the host list
    ${output} =    Read state file    environment
    Should Not Contain    ${output}    ${TEST_PASSWORD}
    Should Not Contain    ${output}    DDCLIENT_HOST=
    ${output} =    Read state file    hosts.json
    Should Not Contain    ${output}    ${TEST_PASSWORD}
    Should Contain    ${output}    ${TEST_HOST}

Check if every secret key of the host is written
    # All keys are written, even empty, so the file has the same shape
    # whatever the protocol
    ${output}  ${rc} =    Execute Command
    ...    runagent -m ${module_id} bash -c 'cut -d= -f1 $AGENT_STATE_DIR/password.env'
    ...    return_rc=True
    Should Be Equal As Integers    ${rc}  0
    Should Be Equal    ${output}    DDCLIENT_APIKEY_${HOST_KEY}\nDDCLIENT_PASSWORD_${HOST_KEY}\nDDCLIENT_SECRETAPIKEY_${HOST_KEY}

Check if a porkbun entry is rendered
    ${output} =    Render in a scratch directory
    ...    [{^id^:^aaaa1111^,^host^:^${PB_HOST}^,^protocol^:^porkbun^,^server^:^^,^login^:^${TEST_LOGIN}^,^root_domain^:^${PB_ROOT}^,^ipv6^:false}]
    ...    DDCLIENT_APIKEY_AAAA1111=${PB_APIKEY}\\nDDCLIENT_SECRETAPIKEY_AAAA1111=${PB_SECRET}\\n
    Should Contain    ${output}    protocol=porkbun, \\\n
    # An empty server falls back to the protocol default
    Should Contain    ${output}    server=api.porkbun.com, \\\n
    Should Contain    ${output}    apikey_env=DDCLIENT_APIKEY_AAAA1111, \\\n
    Should Contain    ${output}    secretapikey_env=DDCLIENT_SECRETAPIKEY_AAAA1111, \\\n
    Should Contain    ${output}    root-domain=${PB_ROOT}, \\\n
    Should End With    ${output}    \n${PB_HOST}
    # porkbun declares no login or password, and the keys stay in the
    # container environment
    Should Not Contain    ${output}    login=
    Should Not Contain    ${output}    password
    Should Not Contain    ${output}    ${PB_APIKEY}
    Should Not Contain    ${output}    ${PB_SECRET}

Check if each host gets its own entry and IPv6 setting
    ${output} =    Render in a scratch directory
    ...    [{^id^:^aaaa1111^,^host^:^${TEST_HOST}^,^protocol^:^dyndns2^,^server^:^^,^login^:^${TEST_LOGIN}^,^root_domain^:^^,^ipv6^:false},{^id^:^bbbb2222^,^host^:^ns8ci.duckdns.org^,^protocol^:^duckdns^,^server^:^^,^login^:^^,^root_domain^:^^,^ipv6^:true}]
    ...    DDCLIENT_PASSWORD_AAAA1111=one\\nDDCLIENT_PASSWORD_BBBB2222=two\\n
    Should Contain    ${output}    password_env=DDCLIENT_PASSWORD_AAAA1111, \\\n${TEST_HOST}\n
    Should Contain    ${output}    password_env=DDCLIENT_PASSWORD_BBBB2222, \\\nusev6=webv6, \\\nwebv6=api6.ipify.org, \\\nns8ci.duckdns.org
    Should Contain X Times    ${output}    usev6=    1

Check if a static address source is rendered
    ${output} =    Render in a scratch directory
    ...    [{^id^:^aaaa1111^,^host^:^${TEST_HOST}^,^protocol^:^dyndns2^,^server^:^^,^login^:^${TEST_LOGIN}^,^root_domain^:^^,^ipv6^:true}]
    ...    DDCLIENT_PASSWORD_AAAA1111=one\\n
    ...    DDCLIENT_IP_SOURCE=static DDCLIENT_STATICV4=192.0.2.20 DDCLIENT_STATICV6=2001:db8::20
    Should Contain    ${output}    usev4=ipv4, ipv4=192.0.2.20\n
    Should Contain    ${output}    usev6=ipv6, \\\nipv6=2001:db8::20, \\\n
    Should Not Contain    ${output}    ipify

Check if a protocol removed from ddclient 4 gets no entry
    # ddclient 4 would replace it with dyndns2 and send the credentials to
    # members.dyndns.org
    ${output} =    Render in a scratch directory
    ...    [{^id^:^aaaa1111^,^host^:^${PB_HOST}^,^protocol^:^googledomains^,^server^:^^,^login^:^^,^root_domain^:^^,^ipv6^:false}]
    Should Not Contain    ${output}    ${PB_HOST}
    Should Not Contain    ${output}    protocol=

Check if the services are running
    ${output}  ${rc} =    Execute Command
    ...    runagent -m ${module_id} systemctl --user is-active ddclient.service ddclient-app.service
    ...    return_rc=True
    Should Be Equal As Integers    ${rc}  0

Check if a single host setup is moved to the host list on update
    # Before the host list, the host lived in the environment and its
    # password in DDCLIENT_PASSWORD
    ${output} =    Replay update hooks
    ...    DDCLIENT_PROTOCOL=dyndns2\\nDDCLIENT_SERVER=${TEST_SERVER}\\nDDCLIENT_HOST=${TEST_HOST}\\nDDCLIENT_LOGIN=${TEST_LOGIN}\\nDDCLIENT_IPV6=webv6\\nDDCLIENT_DAEMON=600\\n
    ...    DDCLIENT_APIKEY=\\nDDCLIENT_PASSWORD=${TEST_PASSWORD}\\nDDCLIENT_SECRETAPIKEY=\\n
    ...    15multi_host
    Should Not Contain    ${output}    DDCLIENT_HOST=
    Should Not Contain    ${output}    DDCLIENT_LOGIN=
    Should Contain    ${output}    DDCLIENT_DAEMON=600
    Should Contain    ${output}    DDCLIENT_IP_SOURCE=web
    Should Contain    ${output}    "host": "${TEST_HOST}"
    Should Contain    ${output}    "login": "${TEST_LOGIN}"
    Should Contain    ${output}    "ipv6": true
    Should Match Regexp    ${output}    DDCLIENT_PASSWORD_[0-9A-F]{8}=${TEST_PASSWORD}
    Should Not Match Regexp    ${output}    (?m)^DDCLIENT_PASSWORD=
    Should Match Regexp    ${output}    password_env=DDCLIENT_PASSWORD_[0-9A-F]{8}, \\\\\nusev6=webv6

Check if a porkbun setup from 1.1.x is repaired on update
    # The 1.1.x UI had only login and password: the community report put the
    # public key in login, the secret key in password, and porkbun.com as
    # server. 10porkbun_keys still reads the single host layout
    ${output} =    Replay update hooks
    ...    DDCLIENT_PROTOCOL=porkbun\\nDDCLIENT_SERVER=porkbun.com\\nDDCLIENT_HOST=${PB_HOST}\\nDDCLIENT_LOGIN=${PB_APIKEY}\\n
    ...    DDCLIENT_PASSWORD=${PB_SECRET}\\n
    ...    10porkbun_keys    15multi_host
    Should Contain    ${output}    server=api.porkbun.com, \\\n
    Should Match Regexp    ${output}    apikey_env=DDCLIENT_APIKEY_[0-9A-F]{8}, \\\\\n
    Should Match Regexp    ${output}    secretapikey_env=DDCLIENT_SECRETAPIKEY_[0-9A-F]{8}, \\\\\n
    # The secret key moved out of the password field, which is cleared
    Should Match Regexp    ${output}    DDCLIENT_APIKEY_[0-9A-F]{8}=${PB_APIKEY}\nDDCLIENT_PASSWORD_[0-9A-F]{8}=\nDDCLIENT_SECRETAPIKEY_[0-9A-F]{8}=${PB_SECRET}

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

Take screenshots of the module pages
    [Documentation]    Capture what cluster-admin shows, for the software center
    ...                entry. Tagged ui: the shared runner skips it unless
    ...                RUN_UI_TESTS is true, since it needs a browser.
    [Tags]    ui
    Import Library    Browser
    New Browser    chromium    headless=True
    New Context    ignoreHTTPSErrors=True    viewport={'width': 1280, 'height': 900}
    Login to cluster-admin
    Go To    https://${NODE_ADDR}/cluster-admin/#/apps/${module_id}
    Wait For Elements State    iframe >>> h2 >> text="Status"    visible    timeout=10s
    # The page fills itself from several tasks: let them land
    Sleep    5s
    Take Screenshot    filename=${OUTPUT DIR}/browser/screenshot/1._Status.png
    Go To    https://${NODE_ADDR}/cluster-admin/#/apps/${module_id}?page=hosts
    Wait For Elements State    iframe >>> h2 >> text="Hosts"    visible    timeout=10s
    Sleep    5s
    Take Screenshot    filename=${OUTPUT DIR}/browser/screenshot/2._Hosts.png
    Go To    https://${NODE_ADDR}/cluster-admin/#/apps/${module_id}?page=settings
    Wait For Elements State    iframe >>> h2 >> text="Settings"    visible    timeout=10s
    Sleep    5s
    Take Screenshot    filename=${OUTPUT DIR}/browser/screenshot/3._Settings.png
    Go To    https://${NODE_ADDR}/cluster-admin/#/apps/${module_id}?page=about
    Wait For Elements State    iframe >>> h2 >> text="About"    visible    timeout=10s
    Sleep    5s
    Take Screenshot    filename=${OUTPUT DIR}/browser/screenshot/4._About.png
    Close Browser

Check if ddclient reads a dyndns2 entry
    # The password goes through password.env, podman --env-file and
    # password_env=: '#' and the space must reach the request untouched
    ${rc} =    Execute Command
    ...    api-cli run module/${module_id}/alter-host --data '{"id":"${host_id}","host":"dyn.${TEST_HOST}","server":"${NO_SERVER}","login":"${TEST_LOGIN}","password":"${TRICKY_PASSWORD}","protocol":"dyndns2","ipv6":false}'
    ...    return_rc=True  return_stdout=False
    Should Be Equal As Integers    ${rc}  0
    ${output} =    Run ddclient once    dyn.${TEST_HOST}
    Should Contain    ${output}    user="${TEST_LOGIN}:${TRICKY_PASSWORD}"
    Should Contain    ${output}    url="https://${NO_SERVER}/nic/update?hostname=dyn.${TEST_HOST}&myip=192.0.2.10"

Check if ddclient reads a porkbun entry
    ${rc} =    Execute Command
    ...    api-cli run module/${module_id}/add-host --data '{"host":"${PB_HOST}","server":"${NO_SERVER}","apikey":"${TRICKY_APIKEY}","secretapikey":"${PB_SECRET}","root_domain":"${PB_ROOT}","protocol":"porkbun","ipv6":false}'
    ...    return_rc=True  return_stdout=False
    Should Be Equal As Integers    ${rc}  0
    ${output} =    Run ddclient once    ${PB_HOST}
    Should Contain    ${output}    root domain ${PB_ROOT}
    Should Contain    ${output}    url="https://${NO_SERVER}/api/json/v3/dns/retrieveByNameType/${PB_ROOT}/A/home"
    # ddclient sends a JSON body whose key order varies between runs
    Should Contain    ${output}    \\"apikey\\":\\"${TRICKY_APIKEY}\\"
    Should Contain    ${output}    \\"secretapikey\\":\\"${PB_SECRET}\\"

Check if ddclient is removed correctly
    ${rc} =    Execute Command    remove-module --no-preserve ${module_id}
    ...    return_rc=True  return_stdout=False
    Should Be Equal As Integers    ${rc}  0

*** Settings ***
Library    SSHLibrary
Resource    ddclient.resource

*** Test Cases ***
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

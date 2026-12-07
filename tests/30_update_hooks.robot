*** Settings ***
Library    SSHLibrary
Resource    ddclient.resource

*** Test Cases ***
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

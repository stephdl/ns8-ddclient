*** Settings ***
Library    SSHLibrary
Resource    ddclient.resource

*** Test Cases ***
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

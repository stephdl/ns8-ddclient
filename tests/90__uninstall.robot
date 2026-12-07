*** Settings ***
Library    SSHLibrary
Resource    ddclient.resource

*** Test Cases ***
Check if ddclient is removed correctly
    ${rc} =    Execute Command    remove-module --no-preserve ${module_id}
    ...    return_rc=True  return_stdout=False
    Should Be Equal As Integers    ${rc}  0

Remove the forge
    Skip If    '${SCENARIO}' != 'update'    only the update scenario adds it
    Execute Command    api-cli run cluster/remove-repository --data '{"name":"stephdl"}'

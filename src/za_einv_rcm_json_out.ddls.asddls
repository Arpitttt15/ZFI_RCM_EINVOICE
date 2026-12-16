@EndUserText.label: 'RCM JSON Preview Result'

define abstract entity ZA_EINV_RCM_JSON_OUT
{
  @EndUserText.label: 'Status'
  Status      : abap.char(1);

  @EndUserText.label: 'Message'
  Message     : abap.string(0);

  @EndUserText.label: 'JSON Payload'
  JsonPayload : abap.string(0);
}

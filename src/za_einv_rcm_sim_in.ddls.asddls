@EndUserText.label: 'RCM Mock Response Action Input'

define abstract entity ZA_EINV_RCM_SIM_IN
{
  HttpCode     : abap.int4;
  ResponseBody : abap.string;
}

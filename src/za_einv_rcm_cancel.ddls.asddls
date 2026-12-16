@EndUserText.label: 'RCM IRN Cancellation Parameters'

define abstract entity ZA_EINV_RCM_CANCEL
{
  @EndUserText.label: 'Cancellation Reason (1-4)'
  CancelReason  : abap.char(1);

  @EndUserText.label: 'Cancellation Remarks'
  CancelRemarks : abap.char(100);
}

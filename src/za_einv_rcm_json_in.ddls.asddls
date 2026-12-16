@EndUserText.label: 'RCM JSON Preview Parameters'

define abstract entity ZA_EINV_RCM_JSON_IN
{
  @EndUserText.label: 'Schema Version'
  SchemaVersion   : abap.char(5);

  @EndUserText.label: 'Self-Invoice Date'
  SelfInvoiceDate : abap.dats;

  @EndUserText.label: 'Place of Supply'
  PlaceOfSupply   : abap.char(2);
}

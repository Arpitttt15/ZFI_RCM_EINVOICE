@EndUserText.label: 'RCM Business Place Address Access'
@AccessControl.authorizationCheck: #MANDATORY
@Metadata.ignorePropagatedAnnotations: true

define view entity ZI_EINV_RCM_BP_ADDR
  as select from I_BusinessPlace as B

  association [1..1] to I_BusinessPlace as _BusinessPlace
    on  _BusinessPlace.CompanyCode   = $projection.CompanyCode
    and _BusinessPlace.BusinessPlace = $projection.BusinessPlace

{
  key B.CompanyCode,
  key B.BusinessPlace,

      B.AddressID,
      B.BusinessPlaceDescription,
      B.BusinessPlaceStartDate,
      B.BusinessPlaceEndDate,

      _BusinessPlace
}

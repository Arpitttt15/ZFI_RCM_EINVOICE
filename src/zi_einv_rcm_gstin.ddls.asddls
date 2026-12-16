@AccessControl.authorizationCheck: #NOT_REQUIRED
@EndUserText.label: 'E-Invoice RCM Supplier GSTIN'
@Metadata.ignorePropagatedAnnotations: true

define view entity ZI_EINV_RCM_GSTIN

  as select from I_Supplier as S

    inner join I_BusinessPartnerSupplier as B
      on S.Supplier = B.Supplier

    left outer join I_Businesspartnertaxnumber as T
      on  B.BusinessPartner = T.BusinessPartner
      and T.BPTaxType       = 'IN3'

{
  key S.Supplier,

      B.BusinessPartner,

      S.SupplierName,

      coalesce(
        T.BPTaxNumber,
        ''
      ) as SupplierGSTIN,

      case

        when T.BusinessPartner is null
          then 'X'

        when T.BPTaxNumber = ''
          then 'X'

        when upper( T.BPTaxNumber ) = 'URP'
          then 'X'

        else ' '

      end as IsUnregistered

}

export type OfferIncoterm='FOB'|'CFR'|'CIF'|'DDP'
export type OfferCostInputs={
  productCostUsdMt:number
  processingUsdMt:number
  packagingUsdMt:number
  inlandLogisticsUsdMt:number
  exportPortUsdMt:number
  oceanFreightUsdMt:number
  insurancePct:number
  destinationDutyPct:number
  destinationDeliveryUsdMt:number
  contingencyPct:number
  targetMarginPct:number
}
export type OfferCostEstimate={
  incoterm:OfferIncoterm
  breakdown:{product:number;processing:number;packaging:number;inlandLogistics:number;exportPort:number;oceanFreight:number;insurance:number;destinationDuty:number;destinationDelivery:number;contingency:number}
  estimatedCostUsdMt:number
  recommendedOfferUsdMt:number
  grossProfitUsdMt:number
  targetMarginPct:number
}
const fields: (keyof OfferCostInputs)[]=['productCostUsdMt','processingUsdMt','packagingUsdMt','inlandLogisticsUsdMt','exportPortUsdMt','oceanFreightUsdMt','insurancePct','destinationDutyPct','destinationDeliveryUsdMt','contingencyPct','targetMarginPct']
export function estimateOfferCost(input:OfferCostInputs,incoterm:OfferIncoterm):OfferCostEstimate{
  for(const field of fields){const n=input[field];if(!Number.isFinite(n)||n<0)throw new Error(`${field} must be a non-negative finite number.`)}
  if(input.insurancePct>100||input.destinationDutyPct>100||input.contingencyPct>100||input.targetMarginPct>=90)throw new Error('Rate inputs are outside supported bounds; target margin must be below 90%.')
  const fob=input.productCostUsdMt+input.processingUsdMt+input.packagingUsdMt+input.inlandLogisticsUsdMt+input.exportPortUsdMt
  const freight=['CFR','CIF','DDP'].includes(incoterm)?input.oceanFreightUsdMt:0
  const cfr=fob+freight
  const insurance=['CIF','DDP'].includes(incoterm)?cfr*1.1*input.insurancePct/100:0
  const cif=cfr+insurance
  const duty=incoterm==='DDP'?cif*input.destinationDutyPct/100:0
  const delivery=incoterm==='DDP'?input.destinationDeliveryUsdMt:0
  const base=cif+duty+delivery
  const contingency=base*input.contingencyPct/100
  const estimatedCost=base+contingency
  const offer=estimatedCost/(1-input.targetMarginPct/100)
  const round=(n:number)=>Math.round((n+Number.EPSILON)*100)/100
  return{incoterm,breakdown:{product:round(input.productCostUsdMt),processing:round(input.processingUsdMt),packaging:round(input.packagingUsdMt),inlandLogistics:round(input.inlandLogisticsUsdMt),exportPort:round(input.exportPortUsdMt),oceanFreight:round(freight),insurance:round(insurance),destinationDuty:round(duty),destinationDelivery:round(delivery),contingency:round(contingency)},estimatedCostUsdMt:round(estimatedCost),recommendedOfferUsdMt:round(offer),grossProfitUsdMt:round(offer-estimatedCost),targetMarginPct:input.targetMarginPct}
}

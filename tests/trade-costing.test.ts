import {describe,it,expect} from 'vitest'
import {estimateOfferCost,type OfferCostInputs} from '../src/lib/trade-costing'
const costs:OfferCostInputs={productCostUsdMt:2500,processingUsdMt:120,packagingUsdMt:80,inlandLogisticsUsdMt:95,exportPortUsdMt:65,oceanFreightUsdMt:180,insurancePct:.5,destinationDutyPct:8,destinationDeliveryUsdMt:110,contingencyPct:2,targetMarginPct:15}
describe('export offer cost model',()=>{
 it('builds a transparent FOB estimate and solves for gross margin rather than markup',()=>{const r=estimateOfferCost(costs,'FOB');expect(r.estimatedCostUsdMt).toBe(2917.2);expect(r.breakdown.oceanFreight).toBe(0);expect(r.recommendedOfferUsdMt).toBe(3432);expect((r.recommendedOfferUsdMt-r.estimatedCostUsdMt)/r.recommendedOfferUsdMt*100).toBeCloseTo(15,1)})
 it('adds freight and insurance/duty only when covered by the selected Incoterm',()=>{const fob=estimateOfferCost(costs,'FOB'),cfr=estimateOfferCost(costs,'CFR'),cif=estimateOfferCost(costs,'CIF'),ddp=estimateOfferCost(costs,'DDP');expect(cfr.estimatedCostUsdMt).toBeGreaterThan(fob.estimatedCostUsdMt);expect(cif.breakdown.insurance).toBeGreaterThan(0);expect(ddp.breakdown.destinationDuty).toBeGreaterThan(0);expect(ddp.breakdown.destinationDelivery).toBe(110);expect(fob.breakdown.destinationDuty).toBe(0)})
 it('rejects negative costs, invalid rates, and excessive target margin',()=>{expect(()=>estimateOfferCost({...costs,productCostUsdMt:-1},'FOB')).toThrow(/non-negative/);expect(()=>estimateOfferCost({...costs,targetMarginPct:90},'FOB')).toThrow(/bounds/)})
})

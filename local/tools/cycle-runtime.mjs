/** Cooperative cancellation in the provider process; no handler is installed for unrelated CLI use. */
import {assertCycleAllowed} from './search-controller.mjs';
import {getCareerOpsRoot} from '../../path-resolver.mjs';
let controller;
export function cycleSignal(){
 if(!process.env.APPLYSPACE_RUN_ID)return undefined;
 if(!controller){controller=new AbortController();process.on('SIGTERM',()=>{const e=Error('Processing paused or stopped by you; unfinished output is saved.');e.paused=true;e.controlled=true;controller.abort(e);});}
 assertCycleAllowed(getCareerOpsRoot());return controller.signal;
}
export function requestSignal(timeout){const signal=cycleSignal();return signal?AbortSignal.any([signal,AbortSignal.timeout(timeout)]):AbortSignal.timeout(timeout);}
export function cycleBoundary(){cycleSignal();}

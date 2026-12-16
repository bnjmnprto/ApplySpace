import {readFileSync} from 'node:fs';import {processCorrespondence} from './correspondence.mjs';
const input=JSON.parse(readFileSync(0,'utf8'));if(!Array.isArray(input.messages)||input.messages.length>500||!Array.isArray(input.jobs))throw Error('Invalid bounded correspondence input');console.log(JSON.stringify(processCorrespondence(input.messages,input.jobs,input.existing||[],input.accountId)));

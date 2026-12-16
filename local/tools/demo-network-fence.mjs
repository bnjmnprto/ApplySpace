import http from 'node:http';import https from 'node:https';import net from 'node:net';import tls from 'node:tls';
if(process.env.APPLYSPACE_DEMO==='1'){
 const denied=()=>{throw Error('Demo isolation: external networking is disabled')};
 globalThis.fetch=async()=>denied();http.request=denied;http.get=denied;https.request=denied;https.get=denied;net.connect=denied;net.createConnection=denied;tls.connect=denied;
}

"use client";
import { useEffect,useRef } from 'react';
import { useApply } from './apply-provider';
export function NativeHandoff() {
 const {open}=useApply();const started=useRef(false);
 useEffect(()=>{if(started.current)return;const p=new URLSearchParams(window.location.search);if(p.get('native')!=='review')return;const url=p.get('url');if(!url)return;try{if(new URL(url).protocol!=='https:')return;}catch{return;}started.current=true;void open(url,{company:p.get('company')||'',n:p.get('n')||'',from:'/apply',prefill:false});},[open]);
 return null;
}

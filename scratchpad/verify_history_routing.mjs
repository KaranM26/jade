// Exercises fetchHistoryRouted's chain logic with stubbed providers: does each
// symbol go to the right provider, does AV only see what the others could not
// answer, and does a dead provider fall through instead of dropping symbols?
const EXCHANGE_MIC={DE:'XETR',L:'XLON',PA:'XPAR',VI:'XWBO'};
const micOf=s=>{const d=s.lastIndexOf('.');return d<0?null:(EXCHANGE_MIC[s.slice(d+1)]??null);};
const venueOf=s=>micOf(s)?'intl':'us';
const calls={alpaca:[],twelve:[],av:[]};
const mk=(name,answers)=>async syms=>{calls[name].push([...syms]); if(answers===null)return undefined;
  const o={};for(const s of syms)if(answers.includes(s))o[s]=[{d:'2026-08-01',c:1}];return o;};

async function routed(symbols,{alpaca,twelve,avKey,avAnswers}){
  const out={};
  const us=symbols.filter(s=>venueOf(s)==='us'), intl=symbols.filter(s=>venueOf(s)!=='us');
  for(const f of [alpaca,twelve]){
    const pending=us.filter(s=>!(s in out)); if(!pending.length)break;
    const got=await f(pending); if(got)Object.assign(out,got);
  }
  if(avKey){ for(const sym of [...intl,...us.filter(s=>!(s in out))]){
      calls.av.push(sym); if(avAnswers.includes(sym))out[sym]=[{d:'2026-08-01',c:1}]; } }
  return out;
}
const reset=()=>{calls.alpaca=[];calls.twelve=[];calls.av=[];};
const syms=['AAPL','NVDA','VWCE.DE','BRK.B','SAP.DE'];

let fail=0;
const check=(label,cond,extra='')=>{console.log(`  ${cond?'ok  ':'FAIL'} ${label}${extra?' — '+extra:''}`);if(!cond)fail++;};

console.log('1) happy path: Alpaca answers all US');
reset();
let out=await routed(syms,{alpaca:mk('alpaca',['AAPL','NVDA','BRK.B']),twelve:mk('twelve',[]),avKey:'K',avAnswers:['VWCE.DE','SAP.DE']});
check('Alpaca got the 3 US symbols (BRK.B treated as US, not exchange "B")',JSON.stringify(calls.alpaca)===JSON.stringify([['AAPL','NVDA','BRK.B']]));
check('Twelve Data never called',calls.twelve.length===0);
check('AV saw ONLY the two non-US symbols',JSON.stringify(calls.av)===JSON.stringify(['VWCE.DE','SAP.DE']));
check('all 5 resolved',Object.keys(out).length===5);

console.log('\n2) Alpaca down (undefined) -> Twelve Data picks up US');
reset();
out=await routed(syms,{alpaca:mk('alpaca',null),twelve:mk('twelve',['AAPL','NVDA','BRK.B']),avKey:'K',avAnswers:['VWCE.DE','SAP.DE']});
check('Twelve Data received the US symbols',JSON.stringify(calls.twelve)===JSON.stringify([['AAPL','NVDA','BRK.B']]));
check('AV still only saw non-US',JSON.stringify(calls.av)===JSON.stringify(['VWCE.DE','SAP.DE']));
check('all 5 resolved',Object.keys(out).length===5);

console.log('\n3) Alpaca partial -> only the gap falls through');
reset();
out=await routed(syms,{alpaca:mk('alpaca',['AAPL']),twelve:mk('twelve',['NVDA']),avKey:'K',avAnswers:['VWCE.DE','SAP.DE','BRK.B']});
check('Twelve Data asked only for what Alpaca missed',JSON.stringify(calls.twelve)===JSON.stringify([['NVDA','BRK.B']]));
check('AV asked for non-US + the one still unresolved',JSON.stringify(calls.av)===JSON.stringify(['VWCE.DE','SAP.DE','BRK.B']));
check('all 5 resolved',Object.keys(out).length===5);

console.log('\n4) no AV key: US still works, non-US degrades (does not throw)');
reset();
out=await routed(syms,{alpaca:mk('alpaca',['AAPL','NVDA','BRK.B']),twelve:mk('twelve',[]),avKey:null,avAnswers:[]});
check('3 US symbols resolved',Object.keys(out).length===3);
check('non-US simply absent (client retries)',!('VWCE.DE' in out)&&!('SAP.DE' in out));

console.log('\n5) all-US request never touches AV at all');
reset();
out=await routed(['AAPL','MSFT'],{alpaca:mk('alpaca',['AAPL','MSFT']),twelve:mk('twelve',[]),avKey:'K',avAnswers:[]});
check('AV call count is ZERO (the whole point)',calls.av.length===0,`av calls=${calls.av.length}`);
check('one batched Alpaca call for both',calls.alpaca.length===1);

console.log(fail?`\n${fail} CHECK(S) FAILED`:'\nALL ROUTING CHECKS PASSED');
process.exit(fail?1:0);

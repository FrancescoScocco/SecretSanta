import test from 'node:test';import assert from 'node:assert/strict';import {randomInt} from 'node:crypto';
// Reference model of SQL rejection-shuffle and augmenting-path feasibility.
function allowed(n,excluded=[]){return Array.from({length:n},(_,i)=>Array.from({length:n},(_,j)=>i!==j&&!excluded.some(([a,b])=>a===i&&b===j)))}
function feasible(a){const n=a.length,matched=Array(n).fill(-1);for(let start=0;start<n;start++){const parent=Array(n).fill(-1),seen=new Set([start]),q=[start];let free=-1;for(let head=0;head<q.length&&free===-1;head++){const left=q[head];for(let r=0;r<n;r++){if(!a[left][r]||parent[r]!==-1)continue;parent[r]=left;if(matched[r]===-1){free=r;break}if(!seen.has(matched[r])){seen.add(matched[r]);q.push(matched[r])}}}if(free===-1)return false;while(free!==-1){const l=parent[free],old=matched.indexOf(l);matched[free]=l;free=old}}return true}
function draw(a){if(!feasible(a))throw Error('impossible');for(let t=0;t<5000;t++){const p=a.map((_,i)=>i);for(let i=p.length-1;i>0;i--){const j=randomInt(i+1);[p[i],p[j]]=[p[j],p[i]]}if(p.every((j,i)=>a[i][j]))return p}throw Error('limit')}
for(const n of [3,5,10,20,50])test(`Estrazione ${n} amici, 100 iterazioni`,()=>{const a=allowed(n);for(let i=0;i<100;i++){const p=draw(a);assert.equal(new Set(p).size,n);assert.ok(p.every((j,k)=>j!==k))}});
test('Esclusioni',()=>{const a=allowed(6,[[0,1],[1,0],[2,3]]);for(let i=0;i<100;i++)assert.ok(draw(a).every((j,k)=>a[k][j]))});
test('Impossibile',()=>assert.throws(()=>draw(allowed(3,[[0,1],[0,2]])),/impossible/));
test('Hall: impossibile anche se nessuna riga è vuota',()=>assert.equal(feasible([[false,false,true],[false,false,true],[true,true,false]]),false));

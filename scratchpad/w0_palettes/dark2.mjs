import { cr } from "./palettes.mjs";
export const DARK2 = [
 { id:"ginkgo-dark", bg:"#101310", surface:"#1F251E", ink:"#EEF0EC", ink2:"#A9B2A7", line:"#30392F",
   hero:"#2C3D2A", heroInk:"#F6F4F2", heroInk2:"#C6D3C3", accent:"#9DC498", onAccent:"#101310",
   soft:"#273226", softInk:"#C3D9BE", pop:"#F26A5E", pos:"#82C98A", neg:"#F2766A",
   cats:["#8FB08A","#F26A5E","#B7C9B3","#F4A99B","#CFC8BB"] },
 { id:"garden-dark", bg:"#13110C", surface:"#232018", ink:"#F1ECE4", ink2:"#B5AC9C", line:"#363126",
   hero:"#3B3319", heroInk:"#F3EAF6", heroInk2:"#D5C7DD", accent:"#CDBBE0", onAccent:"#13110C",
   soft:"#2D2636", softInk:"#DACBE7", pop:"#E9A5A1", pos:"#9DC27A", neg:"#F2846B",
   cats:["#B39C5E","#E9A5A1","#BCA8CF","#D4C38A","#93A66E"] }];
const C=[["ink","surface",4.5],["ink2","surface",4.5],["ink2","bg",4.5],["heroInk","hero",4.5],["heroInk2","hero",4.5],["accent","surface",4.5],["onAccent","accent",4.5],["softInk","soft",4.5],["pos","surface",4.5],["neg","surface",4.5],["hero","bg",1.3],["surface","bg",1.15]];
let bad=0;for(const p of DARK2){const f=C.map(([a,b,m])=>{const r=cr(p[a],p[b]);if(r<m)bad++;return (r<m?"✗":"")+a+"/"+b+" "+r.toFixed(2)});
console.log(p.id,"\n  "+f.join("  "),"\n  cats vs card",p.cats.map(c=>cr(c,p.surface).toFixed(1)).join(" "),"\n  pop vs loss ΔL",(cr(p.pop,p.neg)).toFixed(2));}
process.exit(bad?1:0);

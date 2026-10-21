import { cr } from "./palettes.mjs";
export const DARK = [
 { id:"cherry-dark", name:"Cherry · dark", bg:"#0E1311", surface:"#1D2723", ink:"#EEF1EC", ink2:"#A9B3AD", line:"#2E3A35",
   hero:"#10402F", heroInk:"#F6F4F0", heroInk2:"#BFD6CC", accent:"#6CC4A1", onAccent:"#0E1311",
   soft:"#2B2433", softInk:"#D3BCE0", pop:"#B996C6", pos:"#78CB98", neg:"#F07A73",
   cats:["#3FA37F","#E0605F","#B996C6","#8FC2AF","#E3A9A9"] },
 { id:"zest-dark", name:"Zest · dark", bg:"#111410", surface:"#212720", ink:"#EFEDE4", ink2:"#ADB3A7", line:"#323A30",
   hero:"#2E3A2B", heroInk:"#F3EFE2", heroInk2:"#C9CFBF", accent:"#FADD43", onAccent:"#111410",
   soft:"#302D1C", softInk:"#F2DE7A", pop:"#FADD43", pos:"#7FC488", neg:"#F08066",
   cats:["#8FA886","#FADD43","#C3CCB3","#D8C49F","#8FA6B5"] }];
const C=[["ink","surface",4.5],["ink2","surface",4.5],["ink2","bg",4.5],["heroInk","hero",4.5],["heroInk2","hero",4.5],["accent","surface",4.5],["onAccent","accent",4.5],["softInk","soft",4.5],["pos","surface",4.5],["neg","surface",4.5],["hero","bg",1.3],["surface","bg",1.15]];
let bad=0;for(const p of DARK){console.log(p.id);for(const[f,b,m]of C){const r=cr(p[f],p[b]);if(r<m)bad++;console.log(`  ${r<m?"✗":" "} ${f}/${b} ${r.toFixed(2)} (min ${m})`);}
 console.log("  cats vs card",p.cats.map(c=>cr(c,p.surface).toFixed(1)).join(" "));}
process.exit(bad?1:0);

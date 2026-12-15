const $=s=>document.querySelector(s), all=s=>Array.from(document.querySelectorAll(s))
$('#print').onclick=()=>window.print()
function choose(selector,draw){let buttons=all(selector+' button');buttons.forEach((b,i)=>b.onclick=()=>{buttons.forEach(x=>x.setAttribute('aria-pressed',x===b));draw(i)});buttons[0]?.click()}
choose('#scenes',i=>{
const cases=[[[0,0,1],'Cada loja conhece seu destino.','A integradora Ponte atende as duas filiais da Aurora em A1. A Ipê usa outra integração e vende em A2.'],[[2,0,1],'Só a filial 05 vai para Q1.','A consulta em excesso fica contida. A filial continua vendendo em outra infraestrutura. A filial 06 e a Ipê ficam onde estavam.'],[[2,2,1],'A contenção vale para toda a Ponte.','As duas filiais seguem vendendo no ambiente de quarentena. A Ipê permanece em A2. Uma nova loja da Ponte também entra em Q1.'],[[3,0,1],'A filial 05 fica isolada e bloqueada.','O ambiente de risco recebe apenas o tratamento permitido do incidente. A reserva também recusa novas vendas dessa filial.'],[[4,4,5],'A região A saiu de serviço.','As próximas vendas usam as reservas B1 e B2 após o corte seguro. As compras anteriores continuam referenciando a origem. O cadastro habitual não muda.']]
const [targets,title,caption]=cases[i],names=['Aurora · 05','Aurora · 06','Padaria Ipê'],dest=['A1 · Aurora','A2 · Ipê','Q1 · Contenção','Q2 · Bloqueio','B1 · Reserva','B2 · Reserva'],colors=['#77e3c2','#88c7fd','#ffca78','#ffa2a0','#77e3c2','#88c7fd']
let visible=i===4?[4,5,0]:[0,1,i===3?3:2],nodes='',lines=''
function node(x,y,name,sub,c){return '<g transform="translate('+x+' '+y+')"><rect width="220" height="74" rx="12" fill="#112f3e" stroke="'+c+'"/><circle cx="21" cy="25" r="5" fill="'+c+'"/><text x="37" y="32" fill="#fff" font-size="19" font-weight="600">'+name+'</text><text x="37" y="56" font-size="14" fill="'+c+'">'+sub+'</text></g>'}
targets.forEach((d,j)=>{const y=14+j*96,n=visible[j],c=colors[d],end=51+visible.indexOf(d)*96+(targets.filter(t=>t===d).length>1?(j===0?-9:9):0)
 nodes+=node(4,y,names[j],j===2?'Outra integração':'Via Ponte',c)+node(555,y,i===4&&j===2?'Stamp A':dest[n],i===4&&j===2?'Indisponível':targets.includes(n)?n===3?'Vendas suspensas':'Vendas ativas':'Em espera',targets.includes(n)?colors[n]:'#92a6ae')
 lines+='<path d="M224 '+(y+37)+' C365 '+(y+37)+' 390 '+end+' 545 '+end+'" fill="none" stroke="'+c+'" stroke-width="3" '+(d===3?'stroke-dasharray="6 6"':'')+'/><path d="M541 '+(end-6)+' l12 6 -12 6Z" fill="'+c+'"/>'
})
$('#lines').innerHTML=lines;$('#nodes').innerHTML=nodes
$('#caption').innerHTML='<b>'+title+'</b>'+caption+'<div class="smallmap">'+names.map((s,k)=>s+' → '+dest[targets[k]]).join('<br>')+'</div>'
})
choose('#bytes',i=>$('#explain').textContent=['Posições 1–4 · Versão 1 e identificador 200. Neste perfil de teste, uma solicitação financeira.','Posições 5–20 · O primeiro dígito hexadecimal 3 corresponde a 0011. Os bits 3 e 4 estão ligados. Não há mapa secundário.','Posições 21–26 · Campo 3, código de processamento com seis dígitos. A leitura da biblioteca remove o preenchimento à esquerda.','Posições 27–38 · Campo 4, valor de 10000 unidades menores. Com duas casas em BRL, são R$ 100,00.'][i])
if($('#calc')){
 const inputs=all('#calc input')
 function calc(){const [max,used,held,need]=inputs.map(x=>{x.previousElementSibling.value=x.value;return +x.value}),margin=max-used-held-need
 $('#calc [role]').textContent=max+' − '+used+' − '+held+' − '+need+' = '+margin+' vendas/s. '+(margin>=0?'A Aurora cabe no limite informado.':'Faltam '+(-margin)+' vendas/s. Não promover o grupo inteiro.')}
 inputs.forEach(x=>x.oninput=calc);calc()
}

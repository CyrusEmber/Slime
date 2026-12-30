// The project board only reads completed local runs.
(()=>{
 const board=document.querySelector('#perfBoard'), content=board.querySelector('#perfContent')
 const names={game:'常规游戏',valley:'山谷路线',shore:'夜间浅滩',world:'世界加载',water:'水体渲染',buoyancy:'浮力探针',ai:'生物 AI',gpu:'4K GPU 分项'}
 let selected='game', records=[]
 function add(parent,tag,text,style){
  const el=document.createElement(tag)
  if(text!=null)el.textContent=text
  if(style)el.className=style
  parent.append(el)
  return el
 }
 function table(parent,labels){
  const t=add(add(parent,'div',null,'scroll'),'table')
  const row=t.createTHead().insertRow()
  for(const label of labels)add(row,'th',label)
  return t.createTBody()
 }
 function trend(parent,values){
  if(values.length<2){parent.textContent='等待下次采样';return}
  const min=Math.min(...values), range=Math.max(...values)-min
  const svg=document.createElementNS('http://www.w3.org/2000/svg','svg')
  svg.setAttribute('viewBox','0 0 106 28')
  const line=document.createElementNS(svg.namespaceURI,'polyline')
  line.setAttribute('points',values.map((v,i)=>(3+100*i/(values.length-1))+','+(range?24-20*(v-min)/range:14)).join(' '))
  line.setAttribute('stroke','currentColor')
  line.setAttribute('stroke-width',2)
  line.setAttribute('fill','none')
  svg.append(line)
  parent.title=values.map(v=>v.toFixed(3)).join(' → ')
  parent.append(svg)
 }
 function compatible(row){
  return records.filter(r=>r.case===row.case&&!r.error&&r.machine===row.machine&&JSON.stringify(r.env)===JSON.stringify(row.env))
 }
 function change(cell,row,keys){
  if(row.error){cell.textContent='失败';cell.className='bad';return}
  if(row.baseline){cell.textContent='基线';return}
  const ref=compatible(row).find(r=>r.id===row.reference)
  if(!ref){cell.textContent='无匹配基线';return}
  const limits=row.limits||ref.values
  const deltas=keys.filter(k=>k!=='内存变化 MiB'&&limits[k]>0).map(k=>(row.values[k]-limits[k])/limits[k]*100)
  if(!deltas.length){cell.textContent='—';return}
  const delta=Math.max(...deltas)
  cell.textContent=(delta>0?'+':'')+delta.toFixed(1)+'%'+(row.initial?' · 已复测':'')
  cell.className=delta>10?'bad':delta>=5?'warn':'ok'
 }
 function render(){
  content.replaceChildren()
  add(content,'p','耗时单位为 ms。日常每项测一次，合并主分支和发布时取三次中位数，按需复测。点击项目查看实测值与历史。','muted')
  const list=table(content,['项目','批次时间','主要指标','结果','最大增幅','近期主要指标'])
  for(const [key,name] of Object.entries(names)){
   const last=records.filter(r=>r.case===key).at(-1)
   const tr=list.insertRow()
   tr.setAttribute('aria-selected',selected===key)
   add(tr.insertCell(),'button',name).onclick=()=>{selected=key;render()}
   if(!last){add(tr,'td','尚未采样','muted').colSpan=5;continue}
   add(tr,'td',last.time.slice(5,16).replace('T',' '))
   const keys=Object.keys(last.values||{})
   add(tr,'td',last.error?'查看错误':keys[0])
   add(tr,'td',last.error?'—':last.values[keys[0]].toFixed(3))
   change(tr.insertCell(),last,keys)
   if(!last.error)trend(tr.insertCell(),compatible(last).slice(-20).map(r=>r.values[keys[0]]))
  }
  const title=add(content,'div',null,'row')
  add(title,'h2',names[selected])
  add(title,'code','python -B tools/performance.py '+selected)
  const runs=records.filter(r=>r.case===selected).reverse()
  if(!runs.length)return
  const picker=add(title,'select',null,'push')
  picker.setAttribute('aria-label','历史记录')
  runs.forEach(r=>picker.add(new Option(r.time.slice(0,19).replace('T',' ')+(r.error?' · 失败':r.baseline?' · 基线':''),r.id)))
  const detail=add(content,'div')
  picker.onchange=()=>{
   detail.replaceChildren()
   const r=runs[picker.selectedIndex]
   add(detail,'small',r.commit.slice(0,10)+(r.dirty?' · 工作区有改动':'')+(r.reference?' · 对比 '+r.reference:''))
   if(r.error){add(detail,'p',r.error,'bad');return}
   if(r.check_failure)add(detail,'p',r.check_failure,'bad')
   if(r.machine)add(detail,'small','电脑编号 '+r.machine)
   add(detail,'small',[...r.env.slice(0,2),r.env[2].join(' × '),...r.env.slice(3)].join(' · '))
   if(r.last_good){
    const changes=add(detail,'details')
    add(changes,'summary','上次正常批次 '+r.last_good+' 以来的游戏提交')
    if(!r.commits?.length)add(changes,'small',r.commits?'没有相关提交，请检查本地改动和运行负载。':'本机缺少提交记录。')
    for(const line of r.commits||[])add(changes,'small',line)
   }
   if(r.initial)add(detail,'small',r.retest==='improvement'?'初测有指标改善超过 5%，下表显示复测结果。':'初测有指标超过基线 10%，下表显示复测结果。')
   if(r.tightened)add(detail,'p','本机收紧项目：'+Object.entries(r.tightened).map(([k,v])=>k+' '+r.limits[k].toFixed(3)+' → '+v.toFixed(3)).join('，'))
   const single=r.samples.length===1
   const body=table(detail,single?['指标','单次实测','较基线']:['指标','第 1 次','第 2 次','第 3 次','中位数','较基线'])
   for(const [key,v] of Object.entries(r.values)){
    const tr=body.insertRow()
    add(tr,'td',key)
    for(const sample of r.samples)add(tr,'td',sample[key].toFixed(3))
    if(!single)add(tr,'td',v.toFixed(3))
    change(tr.insertCell(),r,[key])
   }
   if(r.initial){
    const original=add(detail,'details')
    add(original,'summary','查看初测数据')
    const first=table(original,['指标','第 1 次','第 2 次','第 3 次'])
    for(const key of Object.keys(r.values)){
     const tr=first.insertRow()
     add(tr,'td',key)
     for(const sample of r.initial)add(tr,'td',sample[key].toFixed(3))
    }
   }
  }
  picker.onchange()
 }
 async function refresh(){
  content.textContent='读取中…'
  try{
   const response=await fetch('/api/performance')
   if(!response.ok)throw Error('无法读取性能记录')
   records=await response.json()
   if(!records.some(r=>r.case===selected)&&records.length)selected=records.at(-1).case
   render()
  }catch(error){content.textContent=error.message}
 }
 document.querySelector('#perfOpen').onclick=()=>{board.showModal();refresh()}
 board.querySelector('#perfClose').onclick=()=>board.close()
 board.querySelector('#perfRefresh').onclick=refresh
})()

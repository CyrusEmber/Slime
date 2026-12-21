import * as T from './vendor/three/viewer.js'

const loader = new T.GLTFLoader()
loader.manager.setURLModifier(url => {
  if (!url.startsWith('blob:')) throw Error('仅支持内嵌资源')
  return url
})

// Match the grip controls in the Vespers Blender rig.
// A preview owns a single GLB. Apply each state immediately before its draw.
function emberPreview(scene){
  const layers = new Map([
    // RGB tint, base color weight, emission gain, extra gain above resting strength.
    ['VP.Fire | buried', [.97,.78,.56,.095,.128]],
    ['VP.Sword | Ember', [1,1,1,.45,.99]],
    ['VP.Sword | Spark', [1,2.52,1.81,.85,2.34]],
    ['VP.Fire | heart', [1,1,1,.18,.42]],
    ['VP.Cinders | Wash', [0.84,0.62,0.39,0.022,0.009,0.055]],
    ['VP.Cinders | Banked', [1,0.92,0.61,0.047,0.046,0.265]],
    ['VP.Cinders | Deep', [1,1.52,0.69,0.079,0.188,0.46]],
    ['VP.Cinders | Carmine', [1,2.51,1.18,0.123,0.492,1.05]],
    ['VP.Cinders | Vermilion', [1,4.46,1.83,0.203,1.25,1.41]],
    ['VP.Cinders | Amber', [1,10.83,3.16,0.297,2.67,1.7]],
    ['VP.Cinders | White coal', [1,22.4,10.2,0.407,4.25,1.25]]
  ])
  const materials=new Map()
  scene.traverse(obj=>{
    if(!obj.isMesh)return
    for(const mat of [obj.material].flat()){
      if(mat.emissive && layers.has(mat.name))materials.set(mat,layers.get(mat.name))
    }
  })
  if(![...materials.keys()].some(m=>m.name==='VP.Sword | Ember'))
    throw Error('此版没有可调的余烬材质')
  const tint=new T.Color()
  return ({color,strength})=>{
    tint.set(color) // sRGB color picker to linear RGB
    const extra=Math.max(0,strength-.94)
    for(const [mat,[r,g,b,base,power,boost=0]] of materials){
      mat.emissive.setRGB(Math.min(1,tint.r*r),Math.min(1,tint.g*g),Math.min(1,tint.b*b))
      mat.emissiveIntensity=power*strength+extra*boost
      mat.color.setRGB(Math.min(1,tint.r*r*base),Math.min(1,tint.g*g*base),Math.min(1,tint.b*b*base))
    }
  }
}

// A fixed studio reflection for the sword steel. Both revisions see the same
// light cards, at the same angles, independent of the orbiting camera.
const steelNames=new Set([
  'Left plane','Right plane','Honed','Cutting edge','Burnished','Aged spine',
  'Cold fold','Polished fold','Mill scale','Dark fold','Silver arris','Spine bevel'
].map(name=>'VP.Sword | '+name))

function steelStudio(){
  const w=512,h=256,pixels=new Uint16Array(w*h*4)
  const half=T.DataUtils.toHalfFloat
  const strip=(a,width)=>Math.exp(-Math.pow(Math.sin(a)/width,2))
  for(let y=0;y<h;y++){
    const v=Math.PI*((y+.5)/h-.5)
    const falloff=Math.cos(v)**4
    for(let x=0;x<w;x++){
      const a=Math.PI*(2*(x+.5)/w-1.5)
      const key=5.55*strip(a+.252+.18*v,.073)
      const rim=2.35*strip(a-.93-.24*v,.081)
      const fill=.36*strip(a-.26,.53)
      const light=.043+(key+rim+fill)*falloff
      const i=(y*w+x)*4
      pixels[i]=half(.907*light)
      pixels[i+1]=half(.95*light)
      pixels[i+2]=half(light)
      pixels[i+3]=half(1)
    }
  }
  const map=new T.DataTexture(pixels,w,h,T.RGBAFormat,T.HalfFloatType)
  map.mapping=T.EquirectangularReflectionMapping
  map.colorSpace=T.LinearSRGBColorSpace
  map.needsUpdate=true
  return map
}

export function viewer(host, message) {
  const canvas = host.querySelector('canvas')
  const renderer = new T.WebGLRenderer({canvas, antialias:true, alpha:false})
  renderer.setPixelRatio(Math.min(devicePixelRatio, 2))
  renderer.setClearColor(0x24252a)
  renderer.setScissorTest(true)
  const camera = new T.OrthographicCamera(-1,1,1,-1,.001,100)
  const orbit = new T.OrbitControls(camera, canvas)
  orbit.minZoom=.15
  orbit.maxZoom=30
  const clay = new T.MeshStandardMaterial({color:0xb6b8bc,roughness:.77,side:T.DoubleSide})
  const edges = new T.MeshStandardMaterial({color:0xeac98a,roughness:1,wireframe:true})
  let wireframe=false
  let scenes=[], frame='', span=1, grey=false, controller, generation=0
  let applyEmbers, states, reflection
  const closeUp=()=>reset(8.5)

  function draw(){
    const w=host.clientWidth, h=host.clientHeight
    if(!w || !h || !scenes.length)return
    if(canvas.width!==Math.floor(w*renderer.getPixelRatio())||canvas.height!==Math.floor(h*renderer.getPixelRatio()))
      renderer.setSize(w,h,false)
    const panel=w/scenes.length
    camera.left=-(camera.right=span*panel/h)
    camera.bottom=-(camera.top=span)
    camera.updateProjectionMatrix()
    scenes.forEach((scene,i)=>{
      if(applyEmbers)applyEmbers(states[i])
      renderer.setViewport(i*panel,0,panel,h)
      renderer.setScissor(i*panel,0,panel-1,h)
      scene.overrideMaterial=wireframe?edges:grey&&!applyEmbers?clay:null
      renderer.render(scene,camera)
    })
  }
  function orient(direction){
    camera.position.copy(orbit.target).add(new T.Vector3(...direction).multiplyScalar(5))
    orbit.update()
    draw()
  }
  function reset(zoom=1){
    if(!scenes.length)return
    const box=new T.Box3()
    for(const scene of scenes)box.expandByObject(scene)
    box.getCenter(orbit.target)
    span=box.getSize(new T.Vector3()).length()*.55*Math.max(1,host.clientHeight*scenes.length/host.clientWidth)
    camera.zoom=zoom
    orient([0,0,1])
  }
  function dispose(scene){
    scene.traverse(obj=>{
      if(!obj.isMesh)return
      obj.geometry.dispose()
      for(const mat of [obj.material].flat()){
        for(const map of Object.values(mat))if(map?.isTexture && map!==reflection)map.dispose()
        mat.dispose()
      }
    })
  }
  function clear(){
    generation++
    controller?.abort()
    new Set(scenes).forEach(dispose)
    scenes=[]
    applyEmbers=states=null
    renderer.setScissorTest(false)
    renderer.clear()
    renderer.setScissorTest(true)
    renderer.renderLists.dispose()
  }
  async function show(entries,identity,preview){
    clear()
    const id=generation
    controller=new AbortController()
    const signal=controller.signal
    message.textContent='加载模型…'
    const results=await Promise.allSettled(entries.map(async entry=>{
      const response=await fetch('/model/'+entry.key,{signal})
      if(!response.ok)throw Error('模型缺失')
      const asset=await loader.parseAsync(await response.arrayBuffer(),'')
      const scene=new T.Scene()
      scene.add(asset.scene)
      scene.add(new T.HemisphereLight(0xfff6e7,0x9cabbc,1.75))
      for(const [x,y,z,power] of [[3,5,4,2.6],[-3,1,-3,2],[0,2,-1,1]]){
        const light=new T.DirectionalLight(0xfff6e6,power)
        light.position.set(x,y,z)
        scene.add(light)
      }
      return scene
    }))
    const loaded=results.filter(r=>r.status==='fulfilled').map(r=>r.value)
    if(generation!==id || loaded.length!==entries.length){
      loaded.forEach(dispose)
      if(generation===id)throw Error('模型无法读取，请检查预览文件')
      return
    }
    scenes=loaded
    if(entries.some(e=>e.frame==='hero1/vespers/rest-m'||e.frame==='hero1/assembly/assembly_1')){
      const steel=new Set()
      for(const scene of scenes)scene.traverse(obj=>{
        if(!obj.isMesh)return
        for(const mat of [obj.material].flat())if(steelNames.has(mat.name))steel.add(mat)
      })
      // Use the same reflection across A/B only when the new blade is present.
      if([...steel].some(mat=>mat.name==='VP.Sword | Silver arris')){
        reflection??=steelStudio()
        for(const mat of steel)mat.envMap=reflection
      }
    }
    if(preview){
      applyEmbers=emberPreview(scenes[0])
      states=preview
      scenes=[scenes[0],scenes[0]]
    }
    if(frame!==identity){
      frame=identity
      if(preview)closeUp()
      else reset()
    }
    message.textContent=(scenes.length===2?'视角同步':'单模型')+' · 拖动旋转，右键平移，滚轮缩放，双击定心 · 材质近似'+
      (entries.some(v=>v.mirrored)?' · 镜像来源':'')
    draw()
  }
  canvas.ondblclick=e=>{
    if(!scenes.length)return
    const w=canvas.clientWidth/scenes.length, i=Math.floor(e.offsetX/w)
    if(!scenes[i])return
    const ray=new T.Raycaster()
    ray.setFromCamera({x:(e.offsetX/w-i)*2-1,y:1-2*e.offsetY/canvas.clientHeight},camera)
    const hit=ray.intersectObject(scenes[i],true)[0]
    if(hit){
      camera.position.add(hit.point.clone().sub(orbit.target))
      orbit.target.copy(hit.point)
      orbit.update()
      draw()
    }
  }
  orbit.addEventListener('change',draw)
  new ResizeObserver(draw).observe(host)
  return {show,clear,reset,orient,closeUp,shade(value){grey=value;draw()},
    wire(value){wireframe=value;draw()},
    embers(value){if(applyEmbers){states=value;draw()}}}
}

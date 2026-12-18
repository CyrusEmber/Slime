import * as T from './vendor/three/viewer.js'

const loader = new T.GLTFLoader()
loader.manager.setURLModifier(url => {
  if (!url.startsWith('blob:')) throw Error('仅支持内嵌资源')
  return url
})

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
  let scenes=[], frame='', span=1, grey=false, controller, generation=0
  const center = new T.Vector3()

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
      renderer.setViewport(i*panel,0,panel,h)
      renderer.setScissor(i*panel,0,panel-1,h)
      scene.overrideMaterial=grey?clay:null
      renderer.render(scene,camera)
    })
  }
  function reset(direction=[0,0,1]){
    orbit.target.copy(center)
    camera.position.copy(center).add(new T.Vector3(...direction).multiplyScalar(5))
    camera.zoom=1
    orbit.update()
    draw()
  }
  function dispose(scene){
    scene.traverse(obj=>{
      if(!obj.isMesh)return
      obj.geometry.dispose()
      for(const mat of [obj.material].flat()){
        for(const map of Object.values(mat))if(map?.isTexture)map.dispose()
        mat.dispose()
      }
    })
  }
  function clear(){
    generation++
    controller?.abort()
    scenes.forEach(dispose)
    scenes=[]
    renderer.setScissorTest(false)
    renderer.clear()
    renderer.setScissorTest(true)
    renderer.renderLists.dispose()
  }
  async function show(entries,identity){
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
    const box=new T.Box3()
    for(const scene of scenes)box.expandByObject(scene)
    if(frame!==identity){
      frame=identity
      box.getCenter(center)
      span=box.getSize(new T.Vector3()).length()*.55*Math.max(1,host.clientHeight*scenes.length/host.clientWidth)
      reset()
    }
    message.textContent=(entries.length===2?'视角同步':'单模型')+' · 拖动旋转，右键平移，滚轮缩放，双击定心 · 材质近似'+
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
  return {show,clear,reset,shade(value){grey=value;draw()}}
}

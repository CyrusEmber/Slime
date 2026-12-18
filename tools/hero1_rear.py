import numpy as np


def bezier(controls, steps):
    fraction = np.linspace(0, 1, steps + 1)[:, None]
    points = np.asarray(controls, float)[:, None, :]
    while len(points) > 1:
        points = (1-fraction)*points[:-1] + fraction*points[1:]
    return points[0]


def outline(fitted):
    curves = [
        (75, [(66,910),(68,988),(108,1036),(153,1036)]),
        (10, [(153,1036),(157,1036),(158,1034),(159,1031)]),
        (68, [(159,1031),(172,992),(232,1043),(240,1075)]),
        (10, [(240,1075),(241,1079),(245,1079),(247,1075)]),
        (90, [(247,1075),(275,1019),(235,985),(235,941)]),
        (50, [(235,941),(235,914),(249,891),(258,873)]),
        (13, [(258,873),(261,866),(257,862),(250,865)]),
        (104, [(250,865),(190,891),(135,920),(76,897)]),
        (12, [(76,897),(72,895.44),(65.9,906),(66,910)])]
    if fitted:
        curves[0]=(75,[(66,910),(67,1005),(103,1036),(153,1036)])
        curves[2]=(68,[(159,1031),(172,992),(229,1031),(240,1075)])
        curves[7]=(104,[(250,865),(191,890),(131,924),(76,897)])
        curves[8]=(12,[(76,897),(72,895.04),(65.96,906),(66,910)])
    return np.vstack([bezier(control,count)[:-1] for count,control in curves])


def depth(width, height):
    crown = 118 - .0012*(width-157)**2 - .0016*(height-927)**2
    return (crown + 23*np.exp(-((width-234)/45)**2-((height-1045)/57)**2)
            + 13*np.exp(-((width-230)/42)**2-((height-882)/33)**2)
            - 23*np.exp(-((width-104)/53)**2-((height-1030)/47)**2)
            - 13*np.exp(-((width-233)/37)**2-((height-951)/40)**2))


def shell_envelope(group):
    field=np.full((260,250),-100.,float)
    for part in group.objects:
        if part.name!='Pauldron.R' and not part.name.startswith('R.'):
            continue
        lateral,along,vertical=np.array([vertex.co[:] for vertex in part.data.vertices]).T*1000
        columns=np.rint(-lateral-40).astype(int)
        rows=np.rint(vertical-840).astype(int)
        np.maximum.at(field,(rows,columns),along)
    for iteration in range(45):
        padded=np.pad(field,1,mode='edge')
        field=np.maximum.reduce([field,padded[:-2,1:-1]-.75,padded[2:,1:-1]-.75,
                                 padded[1:-1,:-2]-.75,padded[1:-1,2:]-.75])
    floor=field.copy()
    for iteration in range(300):
        field[1:-1,1:-1]=np.maximum(floor[1:-1,1:-1],.25*(
            field[:-2,1:-1]+field[2:,1:-1]+field[1:-1,:-2]+field[1:-1,2:]))
    for iteration in range(24):
        field[1:-1,1:-1]=.25*(field[:-2,1:-1]+field[2:,1:-1]+field[1:-1,:-2]+field[1:-1,2:])
    def evaluate(lateral,vertical):
        horizontal=lateral-40
        upright=vertical-840
        columns=horizontal.astype(int)
        rows=upright.astype(int)
        return 5.2+sum(field[rows+row,columns+column]*(1-abs(horizontal-columns-column))*
                       (1-abs(upright-rows-row)) for row in (0,1) for column in (0,1))
    return evaluate


def build_rear(mesh, plates, revision, tree, group, chest):
    from mathutils import Vector
    from mathutils.geometry import delaunay_2d_cdt
    fitted = revision>=23
    boundary = outline(fitted)
    count = len(boundary)
    samples = [Vector(point) for point in boundary]
    samples.extend(Vector((lateral,vertical)) for lateral in range(66,265,2) for vertical in range(864,1080,2))
    points,_,triangles,origins,_,_ = delaunay_2d_cdt(samples,[],[list(range(count))],1,.0001)
    mapping = {original:index for index,group in enumerate(origins) for original in group if original<count}
    if fitted:
        used,indices=np.unique(np.array(triangles).ravel(),return_inverse=True)
        mapping={key:int(np.searchsorted(used,value)) for key,value in mapping.items()}
        triangles=indices.reshape(-1,3).tolist()
        points=[points[index] for index in used]
    def face_depth(lateral,vertical):
        original=depth(lateral,vertical)
        if not fitted:
            return original
        return (original-5.5*np.exp(-((vertical-944)/55)**2-((lateral-154)/70)**2)
                -3.5*np.exp(-((vertical-888)/32)**2-((lateral-228)/42)**2)
                -15*np.exp(-((vertical-963)/38)**2-((lateral-239)/33)**2)
                -15*np.exp(-((vertical-1029)/31)**2-((lateral-143)/40)**2))
    if revision>=24:
        face_depth=shell_envelope(group)
    width,height = np.array(points).T
    surface = face_depth(width,height)
    faces = list(triangles)
    offset = len(points)
    faces.extend(tuple(index+offset for index in reversed(face)) for face in triangles)
    for column in range(count):
        start,end = mapping[column],mapping[(column+1)%count]
        faces.append((start,end,end+offset,start+offset))
    front = np.column_stack((-width,surface,height))
    back = front-[0,2.5,0]
    if fitted:
        supports=[group.objects[name] for name in ('Pauldron.R','R.Inner.Wing','R.Rolled.Binding',
                                                    'R.Pauldron.Underturn','R.Mantle.Return')]
        supports.extend(part for part in plates if part.name.startswith('R.Lame'))
        supports.extend(part for part in chest.objects if '.Shell' in part.name or '.Gorget.' in part.name)
        trees=[tree(part,part.matrix_world)[0] for part in supports]
        def fit_distance(point):
            position=Vector(point*.001)
            return min(surface.find_nearest(position)[3] for surface in trees)*1000
        clearance=np.array([fit_distance(point) for point in back])
        print('CHECK rear minimum clearance',clearance.min(),back[clearance.argmin()])
        edge_pairs=np.array(triangles)[:,[0,1,2,1,2,0]].reshape(-1,2)
        rows,cols=np.vstack((edge_pairs,edge_pairs[:,::-1])).T
        degree=np.bincount(rows)
        travel=np.zeros(len(back))
        for iteration in range(6 if revision==23 else 0):
            limit=travel+np.maximum(0,clearance-.7)*.96
            travel=np.minimum(limit,38)
            for smoothing in range(7):
                travel=np.minimum(limit,np.bincount(rows,weights=travel[cols])/degree)
            back[:,1]=surface-2.5-travel
            clearance=np.array([fit_distance(point) for point in back])
        print('CHECK rear fitted',clearance.min(),np.percentile(clearance,[25,50,75]))
        assert np.isfinite(back).all()
    plate = mesh('R.Rear.Leaf',np.vstack((front,back)),faces,
                 [0]*len(triangles)+[2]*len(triangles)+[1]*count)
    plates.append(plate)
    if fitted:
        backing = tree(plate)[0]
        shell = trees[0]
        angles = np.arange(24)*np.pi/12
        lower_seat = (125,929) if revision>=24 else (212,928)
        for lateral,vertical in [(115,954),(205,993),lower_seat]:
            base = []
            cap = []
            for angle in angles:
                position = Vector((-(lateral+2.4*np.cos(angle))*.001,0,(vertical+2.4*np.sin(angle))*.001))
                foot = shell.ray_cast(position+Vector((0,.2,0)),(0,-1,0))[0]
                head = backing.ray_cast(position,(0,1,0))[0]
                assert foot and head and 0 < head.y-foot.y < .006,(lateral,vertical,foot,head)
                base.append(np.array(foot)*1000-[0,.25,0])
                cap.append(np.array(head)*1000+[0,.25,0])
            sides = [(index,(index+1)%24,24+(index+1)%24,24+index) for index in range(24)]
            sides.extend([tuple(reversed(range(24))),tuple(range(24,48))])
            pin = mesh('R.Rear.Seat',base+cap,sides,[2]*26)
            pin_tree=tree(pin)[0]
            assert pin_tree.overlap(shell) and pin_tree.overlap(backing)
            assert not any(pin_tree.overlap(other) for other in trees[1:])

    def molding(name, path, width_mm, rise, closed=False):
        vectors = np.roll(path,-1,axis=0)-np.roll(path,1,axis=0)
        if not closed:
            vectors[0],vectors[-1] = path[1]-path[0],path[-1]-path[-2]
        normals = np.column_stack((-vectors[:,1],vectors[:,0]))/np.linalg.norm(vectors,axis=1)[:,None]
        radius = np.full(len(path),width_mm*.5)
        if not closed:
            radius *= .54+.46*np.sin(np.linspace(0,np.pi,len(path)))**.65
        else:
            for corner in (80,158,309,426):
                distance = abs(np.arange(len(path))-corner)
                radius *= 1-.52*np.exp(-(np.minimum(distance,len(path)-distance)/10)**2)
        angle = np.arange(16)*np.pi/8
        track = path[:,None,:]+normals[:,None,:]*radius[:,None,None]*np.cos(angle)[None,:,None]
        lateral,vertical = track.transpose(2,0,1)
        relief = face_depth(lateral,vertical)+rise*(.38+.62*np.sin(angle))
        vertices = np.stack((-lateral,relief,vertical),axis=2).reshape(-1,3)
        strips = []
        for row in range(len(path) if closed else len(path)-1):
            start = row*16
            end = (row+1)%len(path)*16
            for index in range(16):
                after = (index+1)%16
                strips.append((start+index,end+index,end+after,start+after))
        if not closed:
            strips.extend([tuple(range(16)),tuple(range(len(vertices)-1,len(vertices)-17,-1))])
        return mesh(name,vertices,[tuple(reversed(face)) for face in strips],[1]*len(strips))

    molding('R.Rear.Border',boundary,6.6,2.4,True)
    for name,control,thickness,rise in [
        ('Spine',[(75,903),(118,989),(228,980),(243,1076)],8.2,3.5),
        ('Sweep',[(75,903),(137,969),(230,939),(254,1019)],3.6,1.65),
        ('Arc',[(75,903),(119,934),(178,944),(235,941)],2.3,1.1),
        ('Etching',[(77,903),(125,924),(191,915),(251,871)],.95,.42)]:
        molding('R.Rear.'+name,bezier(control,128),thickness,rise)

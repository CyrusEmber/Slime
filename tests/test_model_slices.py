import unittest
from types import SimpleNamespace
import numpy as np

from tools.model_spatial import Surface, connected_regions, mirror_check
from tools.model_slices import Probe, analyze_slices


class SliceTests(unittest.TestCase):
    def setUp(self):
        p = np.array([[0,0,0],[10,0,0],[10,6,0],[0,6,0],
                      [0,0,2],[10,0,2],[10,6,2],[0,6,2]],float)
        f = [[0,2,1],[0,3,2],[4,5,6],[4,6,7]]
        for i in range(4):
            j = (i+1)%4
            f.extend([[i,j,j+4],[i,j+4,i+4]])
        self.box = Surface(0,0,p,np.array(f))
        self.args = SimpleNamespace(sections=[50],normal=[0,1,0],thickness=True,curvature=False,
                                    radius_mm=None,svg=None,details=None)

    def test_box_and_inverted_winding(self):
        for direction in (1,-1):
            box = Surface(0,0,self.box.points,self.box.faces[:,::direction])
            row = analyze_slices([box],self.args)['rows'][0]
            self.assertEqual(row['closed_area_mm2'],20)
            self.assertEqual(row['normal_chord_mm']['valid'],96)
            self.assertEqual(row['normal_chord_mm']['p10_p50_p90'][1],2)

    def test_open_mesh(self):
        self.box.faces = self.box.faces[2:]
        result = analyze_slices([self.box],self.args)
        self.assertEqual(result['rows'][0]['normal_chord_mm']['valid'],0)
        self.assertTrue(result['rows'][0]['invalid'])

    def test_mixed_winding_and_nested_shells(self):
        p, f = self.box.points, self.box.faces
        other = p*.5+[0,0,4]
        probe = Probe(Surface(0,0,np.vstack([p,other]),np.vstack([f,8+f[:,::-1]])),True)
        self.assertAlmostEqual(probe.chord(np.array([2.,1.,5.]),14),1)
        cavity = p*.5+[2.5,1.5,.5]
        probe = Probe(Surface(0,0,np.vstack([p,cavity]),np.vstack([f,8+f])),True)
        self.assertAlmostEqual(probe.chord(np.array([5.,3.,1.5]),14),.5)

    def test_material_seam(self):
        parts = [Surface(0,i,self.box.points,faces) for i,faces in
                 enumerate([self.box.faces[:6],self.box.faces[6:]])]
        row = analyze_slices(parts,self.args)['rows'][0]
        self.assertEqual((row['contours'],row['closed_area_mm2']),(1,20))
        self.assertEqual(row['normal_chord_mm']['valid'],96)

    def test_weighted_and_located(self):
        tiny = Surface(1,0,self.box.points*.05+[20,2.9,0],self.box.faces)
        row = analyze_slices([self.box,tiny],self.args)['rows'][0]
        metric = row['normal_chord_mm']
        self.assertAlmostEqual(metric['p10_p50_p90'][1],2)
        self.assertEqual(metric['coverage'],1)
        self.assertGreater(metric['min']['xyz_mm'][0],19)

    def test_shifted_symmetry(self):
        self.box.points = np.vstack([self.box.points,[90,30,30]])
        self.assertAlmostEqual(mirror_check([self.box],'x',.01)['plane_mm'],5)

    def test_nearby_curved_sheet_cannot_bend_flat_patch(self):
        flat = np.array([[x,y,0.] for y in range(-4,5) for x in range(-4,5)])
        bent = flat.copy()
        bent[:,2] = .1 + .03*flat[:,0]**2
        faces = []
        for y in range(8):
            for x in range(8):
                i = 9*y+x
                faces.extend([[i,i+1,i+10],[i,i+10,i+9]])
        surface = Surface(0,0,np.vstack([flat,bent]),np.vstack([faces,np.array(faces)+81]))
        probe = Probe(surface,False)
        np.testing.assert_allclose(probe.curvature(np.zeros(3),72,3),[0,0],atol=1e-10)

    def test_ambiguous_shell_does_not_disable_healthy_neighbor(self):
        p, f = self.box.points, self.box.faces
        probe = Probe(Surface(0,0,np.vstack([p,p+[20,0,0]]),np.vstack([f,8+f[2:]])),True)
        self.assertAlmostEqual(probe.chord(np.array([5.,3.,2.]),2),2)
        self.assertIsNone(probe.chord(np.array([25.,3.,2.]),12))

    def test_regions_and_mirror(self):
        points = np.vstack([self.box.points,self.box.points+20])
        faces = np.vstack([self.box.faces,self.box.faces+8])
        self.assertEqual(connected_regions(Surface(0,0,points,faces))['count'],2)
        self.assertEqual(mirror_check([self.box],'x',.01)['fraction'],1)
        self.box.points[0,0] += 1
        self.assertLess(mirror_check([self.box],'x',.01)['fraction'],1)

    def test_cylinder_principal_values(self):
        n = 128
        angle = np.arange(n)*2*np.pi/n
        points = np.array([[10*np.cos(t),10*np.sin(t),z] for z in range(-5,6) for t in angle])
        faces = []
        for i in range(10*n):
            j = i+1 if (i+1)%n else i+1-n
            faces.extend([[i,j,j+n],[i,j+n,i+n]])
        probe = Probe(Surface(0,0,points,np.array(faces)),False)
        k = probe.curvature(np.array([10,0,0]),10*n,3)
        np.testing.assert_allclose(k,[0,.1],atol=.002)

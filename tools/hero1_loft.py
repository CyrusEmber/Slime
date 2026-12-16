"""Left poleyn. Four constrained tensor Bezier patches sharing the fold.
Run hero1_knee.py -- --loft. Coordinates use the two 800 px ortho cameras.
"""
import numpy as np
from math import comb


def basis(t, degree):
    return np.stack([comb(degree, k) * t**k * (1-t)**(degree-k)
                     for k in range(degree+1)], axis=-1)


def fit_section(u, pts, a, b):
    # Minimize residuals with exact end points and a light fairness penalty.
    B = basis(u, 4)
    D = np.diff(np.eye(5), n=2, axis=0)
    A = np.vstack((B, .18*D))
    rhs = np.vstack((pts, np.zeros((3,3)))) - A[:,[0,-1]] @ np.array([a,b])
    return np.vstack((a, np.linalg.lstsq(A[:,1:-1],rhs,rcond=None)[0], b))


def build(sample, us, ts, scale):
    origin = np.array([.1,-.026,.38])
    step = np.array([scale,scale,-scale])
    measured = (sample-origin)/step+400
    # Lip, top corner, ridge end and lower corner. The outer return is
    # edge-on in front view, so pin its depth from the side camera.
    edges = [
        ([[396,242,168],[412,178,422],[433,318,607]],
         [[218,362,343],[216,366,350],[268,406,487]]),
        ([[402,244,168],[428,181,421],[439,316,606]],
         [[587,410,308],[588,415,316],[548,433,446]])]
    halves = []
    for side, (lip, rim) in enumerate(edges):
        cols = np.where(us*(2*side-1) >= .042)[0][::2*side-1]
        u = (np.abs(us[cols])-.042)/.958
        sections = [fit_section(u, measured[i,cols], lip[k], rim[k])
                    for k,i in enumerate([0,10,-1])]
        # Cubic rails define the hollow above the nose and the lower return.
        # Intermediate rows are handles, not projected source vertices.
        rails = [
            ([[400,252,248],[406,238,341]],[[217,363,345],[216,364,348]]),
            ([[418,201,479],[426,268,550]],[[238,388,396],[254,396,443]])]
        if side:
            rails = [
                ([[412,256,248],[421,240,341]],[[588,411,310],[588,413,314]]),
                ([[433,206,479],[436,268,551]],[[575,420,359],[559,427,408]])]
        parts = []
        for k,(inner,outer) in enumerate(rails):
            net = np.zeros((4,5,3))
            net[0],net[3] = sections[k:k+2]
            net[1:3,0],net[1:3,-1] = inner,outer
            rows = np.where((ts>k-1)&(ts<k))[0]
            U,V = basis(u,4),basis(ts[rows]+1-k,3)
            A = np.einsum('ti,uj->tuij',V,U).reshape(-1,20)
            P = net.reshape(-1,3)
            free = [6,7,8,11,12,13]
            data = measured[rows][:,cols].reshape(-1,3)
            # Reject spikes by iteratively downweighting large residuals.
            D = np.vstack([np.kron(np.eye(4),np.diff(np.eye(5),2,axis=0)),
                           np.kron(np.diff(np.eye(4),2,axis=0),np.eye(5))])
            w = np.ones((len(A),1))
            for _ in range(5):
                P[free] = 0
                lhs = np.vstack((w*A,.22*D))
                rhs = np.vstack((w*data,np.zeros((len(D),3))))-lhs@P
                P[free] = np.linalg.lstsq(lhs[:,free],rhs,rcond=None)[0]
                w = np.minimum(1, 4/(.001+np.linalg.norm(A@P-data,axis=1,keepdims=True)))
            B = basis(np.linspace(0,1,25),4)
            T = basis(np.linspace(0,1,19),3)
            patch = np.einsum('ti,uj,ijc->tuc',T,B,net)
            parts.append(patch[k:])
        halves.append(np.concatenate(parts))
    left,right = halves
    # A separate channel follows the lips through the fold, fading at the tips.
    t = np.linspace(-1,1,len(left))
    depth = 5.45*np.clip((1-np.abs(t))*6+.12,.12,1)
    floor = []
    for f,d in zip([.14,.34,.5,.66,.86],[.48,.94,1,.94,.48]):
        p = (1-f)*left[:,0]+f*right[:,0]
        p[:,1] += d*depth
        floor.append(p)
    grid = np.concatenate((left[:,::-1],np.stack(floor,axis=1),right),axis=1)
    grid = origin+(grid-400)*step
    network = {'Sections':[grid[i] for i in [6,12,24,30]],
               'Rails':[grid[:,j] for j in [6,12,18,36,42,48]]}
    return grid,18,network

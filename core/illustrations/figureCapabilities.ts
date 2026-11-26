/** App-owned additions to the JSON figure catalogue. Never executable model code. */
export const figureCapabilities = `
Additional locally computed premade figures (JSON parameters only, never code):
- gradientDirectional {f in x,y, x,y point, angle in degrees, min:-3,max:3}: gradient and unit directional derivative on level curves.
- lagrange {f,g in x,y,c constraint level,x,y candidate,min,max}: g=c and the objective contour through P. Only labels parallel gradients when independently verified. Supply a feasible candidate from the answer.
- solid3d {kind:"surface", z in x,y, x:[xmin,xmax], y:[ymin,ymax], analysis:true, atX,atY}: interactive tangent plane, partial-derivative slices and Hessian classification at the supplied point. Use for tangent planes, saddle points and extrema, even without a volume.
- greenTheorem {P,Q in x,y,radius:0.25..4,orientation:1|-1}: Green on a disk centered at the origin, smooth fields only; independent numerical line and area integrals.
- stokesTheorem {rotation:a,expansion:b,radius:0.25..3,tilt:-1..1,orientation:1|-1}: only F=(-a*y+b*x,a*x+b*y,b*z), disk x²+y²<=radius² on plane z=tilt*x, normal orientation chosen by right-hand rule.
- gaussTheorem {rotation:a,expansion:b,radius:0.25..3}: only the same field on the sphere centered at the origin with outward normals. a,b in [-3,3]. Never substitute these restricted fields/domains for a different exercise.
- molecule3d {formula,angle?}: H2O, NH3, CH4, CCl4, BF3, CO2 only; 3D balls and bonds, VSEPR geometry and calculated angles. The app checks a supplied angle against its molecular reference. For other molecules use lewisStructure if available.
Prefer these for the corresponding topics. ASCII mathematical expressions are parsed by the app. Never supply JavaScript.
`;

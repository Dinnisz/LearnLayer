/** App-owned additions to the JSON figure catalogue. Never executable model code. */
export const figureCapabilities = `
Additional locally computed premade figures (JSON parameters only, never code):
- gradientDirectional {f in x,y, x,y point, angle in degrees, min:-3,max:3}: gradient and unit directional derivative on level curves.
- lagrange {f,g in x,y,c constraint level,x,y candidate,min,max}: g=c and the objective contour through P. Only labels parallel gradients when independently verified. Supply a feasible candidate from the answer.
- solid3d {kind:"surface", z in x,y, x:[xmin,xmax], y:[ymin,ymax], analysis:true, atX,atY}: interactive tangent plane, partial-derivative slices and Hessian classification at the supplied point. Use for tangent planes, saddle points and extrema, even without a volume.
Prefer these for the corresponding topics. ASCII mathematical expressions are parsed by the app. Never supply JavaScript.
`;

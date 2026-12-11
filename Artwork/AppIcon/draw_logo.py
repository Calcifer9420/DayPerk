from pathlib import Path
import math
import json

ROOT = Path(__file__).resolve().parent
SIZE = 824.0
OUTER = {'cx':397.028168,'cy':574.934204,'rx':257.417328,'ry':55.657269,'angle':-0.276222}
INNER = {'cx':400.130402,'cy':575.477478,'rx':229.479279,'ry':39.551353,'angle':-0.225906}

def ellipse_point(t, ellipse):
    rotation = math.radians(ellipse['angle'])
    x, y = ellipse['rx']*math.cos(t), ellipse['ry']*math.sin(t)
    return (ellipse['cx']+x*math.cos(rotation)-y*math.sin(rotation),
            ellipse['cy']+x*math.sin(rotation)+y*math.cos(rotation))

def bezier_point(t, p0, p1, p2, p3):
    return tuple((1-t)**3*p0[i]+3*(1-t)**2*t*p1[i]+3*(1-t)*t*t*p2[i]+t**3*p3[i] for i in range(2))

LEFT = [ellipse_point(math.pi,OUTER),(126.299462,658.783),(128.426698,741.392),(183.5,824.0)]
RIGHT = [ellipse_point(0,OUTER),(675.0,657.956),(657.5,740.978),(613.5,824.0)]

def point(p):
    return f'{p[0]:.6f} {p[1]:.6f}'

def ellipse_element(ellipse, fill, element_id):
    return f'<ellipse id="{element_id}" cx="{ellipse["cx"]}" cy="{ellipse["cy"]}" rx="{ellipse["rx"]}" ry="{ellipse["ry"]}" transform="rotate({ellipse["angle"]} {ellipse["cx"]} {ellipse["cy"]})" fill="{fill}"/>'

def compound_path(contours):
    paths = []
    for contour in contours:
        if not contour: continue
        paths.append('M '+point(contour[0][:2]))
        for c in contour:paths.append('C '+point(c[2:4])+' '+point(c[4:6])+' '+point(c[6:8]))
        paths.append('Z')
    return ' '.join(paths)

def rgb(values):
    return 'rgb('+','.join(f'{min(255,max(0,v)):.5f}' for v in values)+')'

def gradient_definitions(name, field):
    stops = ''.join(f'<stop offset="{i/32:.6f}" stop-color="{rgb(field["glowColor"])}" stop-opacity="{field["opacity"]*math.exp(-.5*(3*i/32)**2) if i<32 else 0:.9f}"/>' for i in range(33))
    return f'''<linearGradient id="{name}-base" gradientUnits="userSpaceOnUse" x1="0" y1="{field['y0']}" x2="0" y2="{field['y1']}"><stop stop-color="{rgb(field['top'])}"/><stop offset="1" stop-color="{rgb(field['bottom'])}"/></linearGradient>
<radialGradient id="{name}-glow" gradientUnits="userSpaceOnUse" cx="0" cy="0" r="1" gradientTransform="translate({field['cx']} {field['cy']}) scale({field['sx']*3} {field['sy']*3})">{stops}</radialGradient>'''

def painted_field(name):
    return f'<rect width="824" height="824" fill="url(#{name}-base)"/><rect width="824" height="824" fill="url(#{name}-glow)"/>'

geometry = json.loads((ROOT/'geometry.json').read_text())
bowl_path = 'M '+point(LEFT[0])+' C '+' '.join(point(p) for p in LEFT[1:])+' L '+point(RIGHT[3])+' C '+' '.join(point(p) for p in [RIGHT[2],RIGHT[1],RIGHT[0]])+' Z'
handle_path = compound_path(geometry['handle'])
definitions = '\n'.join(gradient_definitions(name,field) for name,field in geometry['fields'].items())
svg = f'''<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 824 824" color-interpolation="sRGB">
<defs>
{definitions}
<linearGradient id="cream" gradientUnits="userSpaceOnUse" x1="0" y1="240" x2="0" y2="635"><stop stop-color="#fff2df"/><stop offset="1" stop-color="#fff1dc"/></linearGradient>
<clipPath id="bowl-clip"><path d="{bowl_path}"/></clipPath>
<clipPath id="handle-area"><rect x="610" y="590" width="214" height="234"/></clipPath>
<clipPath id="handle-clip"><path d="{handle_path}" clip-rule="evenodd"/></clipPath>
<clipPath id="coffee-clip">{ellipse_element(INNER,'white','coffee-geometry')}</clipPath>
</defs>
{painted_field('background')}
<g clip-path="url(#handle-area)"><g clip-path="url(#handle-clip)">{painted_field('cup')}</g></g>
<g id="cup-wall" clip-path="url(#bowl-clip)">{painted_field('cup')}</g>
{ellipse_element(OUTER,'url(#cream)','outer-rim')}
<g id="coffee" clip-path="url(#coffee-clip)">{painted_field('coffee')}</g>
'''
for index,contours in enumerate(geometry['steam']):svg+=f'<path id="steam-{index+1}" d="{compound_path(contours)}" fill="url(#cream)"/>'
svg+='\n</svg>\n'
(ROOT/'touxian-analytic-square.svg').write_text(svg)
html='<!doctype html><html><head><meta charset="utf-8"><style>html,body{margin:0;width:100%;height:100%;overflow:hidden}svg{display:block;width:100vw;height:100vh}</style></head><body>'+svg+'</body></html>'
(ROOT/'render.html').write_text(html)
maximum_residual=0.0
for ellipse in [OUTER,INNER]:
    for i in range(1001):
        x,y=ellipse_point(i*math.tau/1000,ellipse)
        theta=math.radians(ellipse['angle'])
        px=(x-ellipse['cx'])*math.cos(theta)+(y-ellipse['cy'])*math.sin(theta)
        py=-(x-ellipse['cx'])*math.sin(theta)+(y-ellipse['cy'])*math.cos(theta)
        maximum_residual=max(maximum_residual,abs((px/ellipse['rx'])**2+(py/ellipse['ry'])**2-1))
assert maximum_residual<1e-12
for wall in [LEFT,RIGHT]:
    assert bezier_point(0,*wall)==tuple(wall[0]) and bezier_point(1,*wall)==tuple(wall[3])
assert '<image' not in svg and 'base64' not in svg and len(svg)<100000
(ROOT/'geometry-verification.json').write_text(json.dumps({'ellipseEquationMaximumResidual':maximum_residual,'outerEllipse':OUTER,'innerEllipse':INNER,'leftWall':LEFT,'rightWall':RIGHT,'embeddedRasterImages':False,'generationAPIUsed':False,'sourceUsesOriginalImageAtRuntime':False},indent=2))
print(ROOT/'touxian-analytic-square.svg')
print('ellipse equation residual',maximum_residual)

shader_type canvas_item;
render_mode unshaded;
const float grid = 80.0;
uniform vec4 blade_skin : source_color = vec4(1.0);
uniform sampler2D model_tex:filter_nearest,repeat_disable;
vec4 cell(vec2 p){
 vec2 d=vec2(0.22,0.22)/grid;
 return (texture(model_tex,p+d)+texture(model_tex,p-d)+texture(model_tex,p+vec2(d.x,-d.y))+texture(model_tex,p+vec2(-d.x,d.y)))*0.25;
}
void fragment(){
 vec2 p=(floor(UV*grid)+.5)/grid;
 vec4 c=cell(p);
 vec3 col=c.rgb/max(.001,c.a);
 float v=max(col.r,max(col.g,col.b));
 vec3 ink=vec3(.074,.078,.14);
 vec3 outc=ink;
 float alpha=1.;
 if(c.a>.16 && col.b>.7 && col.g>.59 && col.b>col.r*1.05){outc=col.r>.64?vec3(.88,.98,1.):vec3(.43,.78,1.); outc *= blade_skin.rgb;}else if(c.a>.09 && col.r>col.g*1.65 && col.r>col.b*1.52 && col.g<col.b*1.36){
 outc=v<.36?vec3(.68,.09,.19):v<.57?vec3(.87,.13,.24):vec3(.99,.26,.36);
 }else if(c.a<.40){
 vec2 u=vec2(1./grid,0.);
 alpha=step(.90,max(max(cell(p+u).a,cell(p-u).a),max(cell(p+u.yx).a,cell(p-u.yx).a)));
 }else if(col.r>col.g*1.5 && col.r>col.b*1.45 && col.g<col.b*1.22){
 outc=v<.35?vec3(.45,.09,.20):v<.58?vec3(.75,.14,.28):vec3(.97,.26,.36);
 }else if(col.r>col.b*1.13 && col.r>col.g*1.08 && v>.39){
 outc=v<.58?vec3(.43,.25,.29):v<.86?vec3(.75,.47,.34):vec3(.98,.78,.53);
 }else if(col.b>col.r*1.22 && col.b>col.g*1.12){
 outc=v<.25?vec3(.11,.18,.35):v<.34?vec3(.14,.29,.61):v<.48?vec3(.16,.42,.74):vec3(.22,.61,.89);
 }else{
 outc=v<.073?ink:v<.12?vec3(.145,.16,.22):v<.17?vec3(.225,.235,.30):v<.30?vec3(.325,.34,.4):v<.62?vec3(.39,.45,.55):vec3(.88,.75,.61);
 }
 COLOR=vec4(outc,alpha);
}

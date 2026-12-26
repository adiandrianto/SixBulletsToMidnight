// Preview-only safe areas of the 480 x 270 duel.
	float x = px.x;
	float y = px.y;
	float u = min(x,479.0-x);
	float bottom = 269.0-y;
	float t = floor(TIME*10.0)/10.0;
	float top_free = smoothstep(39.,65.,x)*(1.-smoothstep(310.,344.,x));
	float left_free = smoothstep(135.,157.,x);
	float right_free = 1.-smoothstep(287.,325.,x);
	float lower_free = max(left_free*right_free*(1.-smoothstep(1.,12.,bottom)) + smoothstep(280.,304.,x)*(1.-smoothstep(310.,324.,x))*smoothstep(1.,12.,bottom), max(1.-smoothstep(105.,142.,y), smoothstep(255.,340.,x)*(1.-smoothstep(211.,242.,y))));
	float hud = min(mix(top_free,1.,smoothstep(36.,55.,y)),lower_free);
	float intent = (1.-smoothstep(15.,40.,abs(x-240.)))*smoothstep(7.,21.,y);
	hud *= 1.-intent;
	
	float throb = heartbeat(TIME*heart_rate);
	float rim = 1.-smoothstep(0.,46.,u);
	// Critical red has its own pulse in the open sides.
	if(critical>0.){
		float red = (1.-smoothstep(0.,48.+throb*38.,u))*(.44+.56*throb)*critical;
		float fade = red * (.17+.83*hud);
		col = mix(col, vec3(.68,.045,.025),fade*.54);
	}
	// A soft edge light lets the existing film grain carry the texture.
	float shadow = 1.-smoothstep(.21,.75,luma(col));
	if (burn>0.) {
		float level = smoothstep(0.,.51,burn)*(.57+.43*clamp((burn-.45)/.55*.8,0.,1.));
		float pulse = flare_b;
		float warmth = .76+.13*sin(t*3.4+x*.033)+.11*sin(t*2.2-y*.055);
		float bank = smoothstep(77.,155.,y);
		float border = max((1.-smoothstep(0.,20.+pulse*11.,u))*bank,1.-smoothstep(0.,14.+pulse*6.,bottom));
		float pool = max(rim*bank,1.-smoothstep(0.,31.,bottom));
		float mask = max(lower_free,.18*(1.-smoothstep(0.,4.,min(u,bottom))));
		float light = (.33*border+.13*pool)*warmth+pulse*(.22*pool+.11*border);
		vec3 flame = mix(vec3(.78,.155,.032),vec3(1.,.40,.045),border);
		col += flame*light*level*mask*shadow;
		// Thin, broken lines of warm light and occasional flecks of ash.
		float flick = value_noise(vec2(x*.051+t*.26,y*.061+t*.82));
		float ash = max((1.-smoothstep(0.,5.,u))*bank,1.-smoothstep(0.,4.,bottom));
		float wick = smoothstep(.25,.86,flick)*ash;
		col = mix(col,vec3(1.,.80,.27),level*mask*wick*(.41+.23*pulse));
		vec2 mote = vec2(x+floor(2.*sin(t*1.6+y*.03)),y+floor(15.*t));
		vec2 cell = floor(mote/vec2(18.,18.));
		vec2 offset = mod(mote,18.)-floor(vec2(hash(cell),hash(cell+78.))*17.);
		float ember = step(.62-.22*pulse,hash(cell+12.))*step(length(offset),.35);
		float reach = max(1.-smoothstep(0.,62.,bottom),rim*bank);
		col += vec3(1.,.61,.16)*ember*reach*level*mask*(.78+.2*pulse);
	}
	if (poison>0.) {
		float level = smoothstep(0.,.51,poison)*(.57+.43*clamp((poison-.45)/.55*1.143,0.,1.));
		float pulse = flare_p;
		float breath = .82+.18*sin(t*1.8+x*.022);
		float high = 1.-smoothstep(60.,125.,y);
		float distance_px = min(y, u*1.25+max(0.,y-62.)*.4);
		float halo = 1.-smoothstep(0.,33.+pulse*17.,distance_px);
		float border = 1.-smoothstep(0.,11.+pulse*6.,distance_px);
		float falloff = (.34*halo+.15*border)*breath+.31*pulse*halo;
		vec3 vapor = mix(vec3(.055,.20,.105),vec3(.55,.82,.15),.35+.53*border);
		col += vapor*falloff*level*shadow*hud*high;
		// Sparse, short traces gather and fade into the film along the top.
		float seed = hash(vec2(floor(x/64.),19.));
		float dx = abs(mod(x,64.)-floor(12.+40.*seed));
		float cycle = .5+.5*sin(t*(1.+seed)+seed*22.);
		float tip = floor(1.+cycle*cycle*(3.+seed*3.+pulse*3.));
		float bead = (1.-smoothstep(.25,1.8,dx))*(1.-smoothstep(tip-1.,tip+1.,y));
		float stain = (1.-smoothstep(0.,3.,y))*(.46+.35*sin(x*.089+t*.45));
		vec3 liquid = mix(vec3(.22,.42,.062),vec3(.61,.86,.13),cycle);
		float ink = max(stain,bead*cycle)*top_free*level;
		col = mix(col,liquid,ink*(.51+.23*pulse));
	}
	if(hurt>0. && flare_b+flare_p<.01){
		col = mix(col,hurt_color.rgb,.65*hurt*smoothstep(.72,1.09,edge)*hud);
	}

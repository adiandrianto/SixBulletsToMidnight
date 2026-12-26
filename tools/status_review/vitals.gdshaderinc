// Preview-only safe areas of the 480 x 270 duel.
	float x = px.x;
	float y = px.y;
	float u = min(x,479.0-x);
	float bottom = 269.0-y;
	float t = floor(TIME*15.0)/15.0;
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
		float fade = dithered(red,px,6.) * (.17+.83*hud);
		col = mix(col, vec3(.68,.045,.025),fade*.77);
	}
	if(burn>0.){
		float b = clamp((burn-.45)/.55*.8,0.,1.);
		float heat = .35+.65*b;
		float power = smoothstep(0.,.51,burn);
		float flare = flare_b;
		col += vec3(.75,.13,.01)*flare*rim*hud*smoothstep(35.,130.,y);
		// Burning front, orange body, coal edge and incandescent core.
		float fy = y + t*25.;
		float wind = value_noise(vec2(x*.064,fy*.05));
		float detail = value_noise(vec2(x*.19+wind*2.,fy*.102));
		float breaks = value_noise(vec2(x*.031,y*.028+t*1.3));
		float wav = wind*.52+detail*.31+breaks*.17;
		float base = mix(1.,1.9,heat)+flare*1.4;
		float foot = bottom / (15.*base);
		float side_y = smoothstep(84.,158.,y);
		float bank = u / (max(.01,side_y)*12.*base);
		float dist = min(foot,bank);
		float wick = value_noise(vec2(x*.242+.88*wind,fy*.044));
		float fuel = wav*1.27-.23-dist+(.39*wick-.135)*smoothstep(1.,8.,bottom);
		fuel -= .18*(1.-smoothstep(0.,7.,u));
		float exposed = max(lower_free,.40*(1.-smoothstep(0.,3.,min(u,bottom))));
		float visible = power * exposed;
		float glow = (1.-smoothstep(-.8,1.1,dist-.55*wav))*visible;
		col += vec3(.36,.060,.008)*glow*(.68+flare);
		float flame = smoothstep(-.04,.03,fuel);
		vec3 fire = mix(vec3(.78,.155,.032),vec3(1.,.40,.045),smoothstep(.09,.14,fuel));
		fire = mix(fire,vec3(1.,.80,.27),smoothstep(.30,.36,fuel));
		fire = mix(fire,vec3(1.,.94,.68),smoothstep(.55,.68,fuel));
		col = mix(col,fire,flame*visible*.96);
		// Small embers shedding from both edges.
		vec2 sparks = vec2(x+floor(4.*sin(t*2.+y*.052)),y+floor(30.*t));
		vec2 cell = floor(sparks/vec2(11.,14.));
		vec2 dotpx = mod(sparks,vec2(11.,14.))-floor(vec2(hash(cell),hash(cell+78.))*vec2(10.,12.));
		float ember = step(.59-.19*flare,hash(cell+12.))*step(abs(dotpx.x),.3)*step(abs(dotpx.y),1.);
		col += vec3(1.,.61,.16)*ember*power*max(1.-smoothstep(0.,84.,bottom),rim*smoothstep(50.,181.,y))*hud;
	}
	if(poison>0.){
		float p = clamp((poison-.45)/.55*1.143,0.,1.);
		float power = smoothstep(0.,.51,poison);
		float swell = .5+.5*sin(t*2.65);
		float surge = flare_p;
		col += vec3(.22,.46,.07)*surge*rim*hud*(1.-smoothstep(60.,134.,y));
		float span = 1.+.32*p+.55*surge;
		float fog = value_noise(vec2((x+sin(t*1.7+y*.245)*4.)/18.+.27*t,y*.083-t*.5));
		float under = value_noise(vec2(x*.113-t*.28,y*.14+t*.33));
		float height = min(y, u*1.28+max(0.,y-71.)*.38);
		float gas = fog*.76+under*.24+.16*swell-height/(41.*span);
		float veil = dithered(smoothstep(-.4,.8,gas),px,5.)*power*hud*(1.-smoothstep(80.,133.,y));
		vec3 vapor = mix(vec3(.055,.20,.105),vec3(.55,.82,.15),smoothstep(.43,.91,gas));
		col = mix(col,vapor,veil*(.72+surge*.25));
		// Slow viscous beads stretch, detach, then recede.
		float lane = floor(x/32.);
		float seed = hash(vec2(lane,19.));
		float offset = mod(x,32.) - floor(6.+18.*seed);
		float cycle = fract(t*(.27+seed*.16)+hash(vec2(lane,53.)));
		float depth = (5.+seed*10.)*span;
		float hang = depth*smoothstep(.03,.68,cycle)*(1.-smoothstep(.68,.84,cycle));
		float drift = max(cycle-.67,0.);
		float drop_y = floor(depth*smoothstep(.03,.68,cycle)+drift*drift*420.);
		float tip = length(vec2(offset,y-drop_y));
		float r = 1.4+seed*1.6;
		float band = y-(2.+fog*5.+under*2.);
		float pool = min(band,length(vec2(offset*.74,max(0.,y-hang)))-1.2);
		float drip = min(pool,tip-r);
		float clear_intent = 1.-(1.-smoothstep(18.,35.,abs(x-240.)))*smoothstep(9.,21.,y);
		float alpha = clear_intent * max(1.-smoothstep(.0,.85,drip),0.)*top_free*power*(1.-smoothstep(27.,45.,y));
		vec3 liquid = mix(vec3(.22,.42,.062),vec3(.61,.86,.13),smoothstep(-2.8,-.3,drip));
		liquid += vec3(.32,.30,.21)*(1.-step(.95,length(vec2(offset+1.,y-drop_y+1.))));
		col = mix(col,liquid,alpha*.97);
	}
	if(hurt>0. && flare_b+flare_p<.01){
		col = mix(col,hurt_color.rgb,.65*hurt*smoothstep(.72,1.09,edge)*hud);
	}

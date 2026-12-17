/** Decorative network diagram on the sign-in screen. */
export default function VaultArt() {
  return (
    <svg className="vault-art" viewBox="0 0 680 490" fill="none" aria-hidden="true">
      <defs>
        <linearGradient id="edge"><stop stopColor="#238591"/><stop offset=".51" stopColor="#163e56"/><stop offset="1" stopColor="#0f293e"/></linearGradient>
        <linearGradient id="plate" x2="1" y2=".85"><stop stopColor="#38a7a9"/><stop offset=".55" stopColor="#16576b"/><stop offset="1" stopColor="#102f49"/></linearGradient>
        <linearGradient id="crystal" x1=".1" x2=".9" y2="1">
          <stop stopColor="#b3fff3"/><stop offset=".42" stopColor="#50edd1"/><stop offset="1" stopColor="#0ca095"/>
        </linearGradient>
        <radialGradient id="lamp"><stop stopColor="#4cffe0" stopOpacity=".48"/><stop offset="1" stopColor="#29e3c6" stopOpacity="0"/></radialGradient>
        <pattern id="mesh" width="80" height="40" patternUnits="userSpaceOnUse">
          <path d="m0 0 80 40m0-40L0 40" stroke="#80ddd9" strokeOpacity=".12" strokeWidth=".8"/>
          <circle cx="40" cy="20" r="1.4" fill="#98fff1" opacity=".28"/>
        </pattern>
        <radialGradient id="fade"><stop offset=".5" stopColor="white"/><stop offset="1"/></radialGradient>
        <mask id="net"><ellipse cx="340" cy="283" rx="350" ry="204" fill="url(#fade)"/></mask>
        <g id="layer">
          <path d="M183 236v29q0 8 10 13l132 66q15 7 30 0l132-66q10-5 10-13v-29Z" fill="url(#edge)" stroke="#459ca6"/>
          <path d="m193 225 132-66q15-7 30 0l132 66q21 11 0 22l-132 66q-15 7-30 0l-132-66q-21-11 0-22Z" fill="url(#plate)" stroke="#7aded8" strokeWidth="1.6"/>
          <path d="m202 267 40 20" stroke="#76fbe0" strokeWidth="4" strokeLinecap="round"/>
          {[0,1,2,3].map(i => <circle key={i} cx={278+i*10} cy={305+i*5} r="2.5" fill={i < 3 ? '#80ffe2' : '#346379'}/>)}
          {Array.from({length:12},(_,i) => <path key={i} d={`M${388+i*8} ${309-i*4}v11`} stroke="#0a2332" strokeWidth="4" strokeLinecap="round"/>)}
        </g>
        <g id="terminal">
          <ellipse rx="29" ry="13" fill="url(#lamp)"/>
          <path d="m-13 0 13 7 13-7v-9h-26z" fill="#106372" stroke="#4bb3b0"/>
          <path d="m-13-9 13-7 13 7L0-2z" fill="#62e9d1" stroke="#a6fff5"/>
        </g>
      </defs>
      <rect width="680" height="490" fill="url(#mesh)" mask="url(#net)"/>
      <g stroke="#51daca" opacity=".65">
        <path d="m209 285-80 40-74-37m141-25-110-55 76-38m296 149 89 44 66-33m-147-76 115-57-65-33m-204 204-94 47-54-27m251-31 67 34"/>
        <path className="signal" strokeWidth="3" d="m55 288 74 37 80-40m307-121 65 33-115 57m147 76-66 33-89-44"/>
      </g>
      {[[55,288],[162,170],[613,330],[516,164],[164,388],[482,391]].map(([x,y]) =>
        <use key={x} href="#terminal" x={x} y={y}/>)}
      <ellipse cx="340" cy="350" rx="204" ry="107" fill="url(#lamp)" opacity=".44"/>
      <use href="#layer" y="78"/>
      <use href="#layer" y="39"/>
      <use href="#layer"/>
      <path d="m215 236 125-62 125 62-125 62z" stroke="#50dac8" opacity=".7"/>
      <ellipse cx="340" cy="226" rx="148" ry="80" fill="url(#lamp)"/>
      <g className="vault-shield">
        <path d="m350 38 84 32v59q0 69-84 114l-14 4-73-170z" stroke="#39d3c7" strokeWidth="3" fill="#139d9c"/>
        <path d="m336 42 84 32v59q0 69-84 114-84-45-84-114V74Z" fill="url(#crystal)" stroke="#bafff1" strokeWidth="3"/>
        <path d="m336 55 72 28v50q0 59-72 100-72-41-72-100V83Z" stroke="#ecfff9" opacity=".6" strokeWidth="1.5"/>
        <path d="M336 44v200q-82-43-82-111V75Z" fill="#fff" opacity=".14"/>
        <path d="M312 125a24 24 0 1 1 34 22l6 34h-32l6-34q-14-6-14-22" fill="#0b4956" stroke="#82f7da" strokeWidth="2"/>
        <path d="M314 125a22 22 0 0 1 44 0" stroke="#0c3444" strokeWidth="4"/>
      </g>
      {[[207,138],[461,93],[496,175],[184,212]].map(([x,y]) =>
        <path key={x} d={`M${x} ${y}v-40`} stroke="#52e2d0" strokeDasharray="3 6" opacity=".6"/>)}
    </svg>
  );
}

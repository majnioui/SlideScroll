// The windows on the strip: small drawings of everyday Mac apps.
// f is the width as a fraction of the screen; "late" opens partway through the film.
const lights = '<div class="lights"><i></i><i></i><i></i></div>';
const photo = n => `<img src="assets/photo-${n}.webp" alt="" draggable="false">`;
const bar = (title, extra = '') => `<div class="tb">${lights}<b>${title}</b>${extra}</div>`;

const days = Array.from({length: 35}, (_, i) => {
  const d = i - 2, ev = {2: ['a', 'Dentist'], 7: ['b', 'Studio'], 10: ['c', 'Lunch, Ana'], 15: ['a', 'Review'], 16: ['b', 'Flight 18:20'], 17: ['b', 'Lisbon'], 18: ['b', 'Lisbon'], 22: ['c', 'Gym'], 27: ['a', 'Demo day'], 29: ['c', 'Dinner']}[d];
  return `<div class="${d === 15 ? 'today' : ''}"><em>${d < 1 ? 30 + d : d > 31 ? d - 31 : d}</em>${ev ? `<u class="${ev[0]}">${ev[1]}</u>` : ''}</div>`;
}).join('');

const WINDOWS = [
  {f: 1 / 3, cls: 'reminders', html: `${bar('')}<h4>Today</h4><ul><li class="done">Water the plants</li><li>Send the invoice</li><li>Book the train</li><li>Call Nadia back</li><li>Pick up prints</li><li>Update the changelog</li></ul>`},
  {f: 1 / 2, cls: 'browser', html: `<div class="tb">${lights}<div class="url">fieldnotes.example</div></div><div class="page"><div class="cover">${photo(3)}<h4>Four days in the green valley</h4></div><p>We left before the fog lifted. By the second ridge the road had turned to gravel, and the only sound was water.</p><p>Bring a jacket, even in July. The hut opens at six and the bread is gone by seven.</p></div>`},
  {f: 1 / 4, cls: 'weather', html: `${lights}<div class="now"><span>Lisbon</span><strong>24°</strong><span>Mostly sunny</span></div><div class="hours"><div>Now<i></i>24°</div><div>10<i></i>25°</div><div>11<i></i>26°</div><div>12<i></i>27°</div></div><dl><dt>Fri</dt><dd style="--a:20%;--b:80%"></dd><dd>28°</dd><dt>Sat</dt><dd style="--a:10%;--b:70%"></dd><dd>26°</dd><dt>Sun</dt><dd style="--a:5%;--b:55%"></dd><dd>23°</dd><dt>Mon</dt><dd style="--a:15%;--b:65%"></dd><dd>25°</dd></dl>`},
  {f: 1 / 2, cls: 'photos', html: `${bar('Library')}<div class="grid">${[1, 4, 6, 3, 2, 5].map(n => photo(n)).join('')}</div>`},
  {f: 1 / 4, cls: 'messages', html: `${bar('Ana')}<div class="chat"><p class="in">Are you still on the train?</p><p>Two more stops</p><p class="in">Save me the window seat at lunch</p><p>Already done</p><p class="in">You’re the best</p><p class="in">Photos from Sunday? The one with the moon</p><p>Sending them now</p></div><div class="field">Message</div>`},
  {f: 1 / 2, cls: 'music', html: `${lights}<div class="art">${photo(2)}</div><h4>Slack Water</h4><span>The Low Lanterns</span><div class="seek"><i></i></div><div class="times"><em>1:52</em><em>−2:09</em></div><div class="play"><svg viewBox="0 0 24 24"><path d="M12 6v12L3 12zM21 6v12l-9-6z"/></svg><svg class="big" viewBox="0 0 24 24"><path d="M6 4h4v16H6zM14 4h4v16h-4z"/></svg><svg viewBox="0 0 24 24"><path d="M12 6v12l9-6zM3 6v12l9-6z"/></svg></div>`},
  {f: 1 / 3, cls: 'term', html: `${bar('slidescroll')}<pre><s>~/slidescroll</s> swift build -c release
Building for production…
[1/2] Compiling SlideScroll
[2/2] Linking SlideScroll
<q>Build complete!</q>

<s>~/slidescroll</s> swift run core-checks
<q>All checks passed</q>

<s>~/slidescroll</s> <mark> </mark></pre>`},
  {f: 1 / 2, cls: 'cal', html: `${bar('October')}<div class="dow">${['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'].map(d => `<span>${d}</span>`).join('')}</div><div class="days">${days}</div>`},
  {f: 1 / 2, late: true, cls: 'notes', html: `${bar('Notes')}<div class="cols"><aside><div class="on"><b>Trip to Lisbon</b>Flight Friday, 18:20</div><div><b>Shelf, measured twice</b>84 × 22 × 180 cm</div><div><b>Bread, take three</b>75% water, longer rest</div></aside><article><h4>Trip to Lisbon</h4><p>Flight Friday, 18:20. Ana has the keys.</p><p><b>Saturday</b><br>Tiles museum before the queue<br>Lunch by the river<br>Tram up, walk down</p><p><b>Sunday</b><br>Early swim<br>Pastries for the train</p></article></div>`},
  {f: 1 / 2, cls: 'code', html: `${bar('Strip.swift')}<pre><k>struct</k> <t>Column</t> {
    <k>var</k> windows: [<t>Window</t>]
    <k>var</k> width: <t>Double</t>
}

<k>mutating func</k> <f>open</f>(_ window: <t>Window</t>) {
    <c>// Beside the focused column.</c>
    <c>// Nobody else changes width.</c>
    <k>let</k> column = <t>Column</t>(
        windows: [window],
        width: <n>0.5</n>
    )
    columns.<f>insert</f>(column, at: focus + <n>1</n>)
    focus += <n>1</n>
    <f>scrollToFocus</f>()
}</pre>`},
  {f: 1 / 3, cls: 'reminders alt', html: `${bar('')}<h4>Reading</h4><ul><li>The Living Mountain</li><li>Invisible Cities</li><li class="done">A Field Guide to Getting Lost</li><li>The Summer Book</li></ul>`},
];

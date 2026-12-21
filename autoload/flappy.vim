vim9script

# flappy.vim - minimal endless flappy bird.
#
# Smoothness notes:
#  * One repeating timer, no blocking loop, so Vim stays responsive to keys.
#  * Physics step by real elapsed time (reltime), so jitter never changes speed.
#  * Each frame is composed from a few precomputed string pieces and written
#    with a single setbufline(); Vim's terminal redraw only sends the diff.
#  * Colours come from matchadd(), no syntax engine, no cursor motion.

const FRAME_MS = 33         # ~30 fps
const PW = 6                # pipe width
const GAP = 8               # gap height
const SPACING = 26          # columns between pipes
const BX = 10               # bird column (sprite is BW wide; wing + body)
const BW = 4
const SPR_UP = '\(o>'
const SPR_GLIDE = '-(o>'
const SPR_DOWN = '/(o>'
const SPR_DEAD = '\(x>'
const GRAVITY = 70.0        # rows/s^2
const FLAP_V = -21.0        # rows/s
const SPEED0 = 22.0         # columns/s, rises with score
const SPEED_MAX = 34.0
const BEST_FILE = expand('~/.vim/.flappy_best_score')
const BODY = '|####|'
const CAP = '[====]'
const GROUND = repeat('.:..', 30)

var width = 0
var height = 0
var xoff = 0               # left/top padding that centres the field in the window
var yoff = 0
var buf = 0
var timer = -1
var state = 'ready'        # ready | play | dead
var last: list<number> = []
var dead_at: list<number> = []
var y = 0.0
var vy = 0.0
var score = 0
var best = 0
var scroll = 0.0
var pxs: list<float> = []  # pipe x (left edge)
var pgs: list<number> = [] # pipe gap top row
var pdone: list<bool> = []
var flap_t = 9.0           # seconds since last flap (drives the wing)
var sparks: list<list<float>> = []  # [x, y, vx, vy, age, life]
var flap_keys: list<string> = []
var flap_name = 'SPACE'
var quit_key = 'q'
var saved_ve = ''
var cleaning = false
var cursor_hidden = false

def NextGap(prev: number): number
  var hi = height - 2 - GAP
  var g = prev + rand() % 13 - 6
  return g < 1 ? 1 : g > hi ? hi : g
enddef

# Best score lives in BEST_FILE. Reads are lenient (missing/garbage -> 0) and
# writes never raise, so a read-only home can't break the game.
def LoadBest()
  var l = filereadable(BEST_FILE) ? readfile(BEST_FILE, '', 1) : []
  var n = empty(l) ? 0 : str2nr(l[0])
  if n > best
    best = n
  endif
enddef

def SaveBest()
  try
    mkdir(fnamemodify(BEST_FILE, ':h'), 'p')
    writefile([string(best)], BEST_FILE)
  catch
  endtry
enddef

# Called on death and on quit/exit, so a record is never lost mid-run.
def Record()
  LoadBest()  # another Vim may have set a higher score meanwhile
  if score > best
    best = score
    SaveBest()
  endif
enddef

def Rnd(): float
  return (rand() % 1000) / 1000.0
enddef

def Reset()
  if timer != -1
    timer_stop(timer)
    timer = -1
  endif
  sparks = []
  flap_t = 9.0
  y = (height - 1) / 2.0
  vy = 0.0
  score = 0
  scroll = 0.0
  pxs = [width + 12.0]
  pgs = [NextGap((height - GAP) / 2)]
  pdone = [false]
  state = 'ready'
enddef

def Center(s: string): string
  var pad = (width - len(s)) / 2
  return repeat(' ', pad) .. s .. repeat(' ', width - pad - len(s))
enddef

def Render(m1: string = '', m2: string = '')
  # Clip each visible pipe once; rows then only concatenate prepared pieces.
  var pre: list<string> = []
  var body: list<string> = []
  var cap: list<string> = []
  var hole: list<string> = []
  var gts: list<number> = []
  var col = 0
  for i in range(len(pxs))
    var ix = float2nr(floor(pxs[i]))
    if ix >= width || ix + PW <= 0
      continue
    endif
    var cut = ix < 0 ? -ix : 0
    var st = ix < 0 ? 0 : ix
    var vis = PW - cut
    if st + vis > width
      vis = width - st
    endif
    add(pre, repeat(' ', st - col))
    add(body, strpart(BODY, cut, vis))
    add(cap, strpart(CAP, cut, vis))
    add(hole, repeat(' ', vis))
    add(gts, pgs[i])
    col = st + vis
  endfor
  var tail = repeat(' ', width - col)

  var lines: list<string> = [printf(' Score %d   Best %d', score, best)]
  var np = len(gts)
  for r in range(height - 1)
    var row = ''
    for k in range(np)
      var g = gts[k]
      var p = hole[k]
      if r < g - 1 || r > g + GAP
        p = body[k]
      elseif r == g - 1 || r == g + GAP
        p = cap[k]
      endif
      row ..= pre[k] .. p
    endfor
    add(lines, row .. tail)
  endfor

  var br = float2nr(y)
  if br > height - 2
    br = height - 2
  endif
  for p in sparks
    var c = float2nr(floor(p[0]))
    var r = float2nr(floor(p[1]))
    if c >= 0 && c < width && r >= 0 && r <= height - 2
      var f = p[4] / p[5]
      var ch = f < 0.4 ? '*' : f < 0.75 ? '+' : "'"
      var sl = lines[r + 1]
      lines[r + 1] = strpart(sl, 0, c) .. ch .. strpart(sl, c + 1)
    endif
  endfor

  var spr = state == 'dead' ? SPR_DEAD : SPR_GLIDE
  if state != 'dead'
    if flap_t < 0.07
      spr = SPR_UP
    elseif flap_t >= 0.12 && flap_t < 0.24
      spr = SPR_DOWN
    endif
  endif
  var l = lines[br + 1]
  lines[br + 1] = strpart(l, 0, BX) .. spr .. strpart(l, BX + BW)

  add(lines, strpart(GROUND, float2nr(scroll) % 4, width))

  if m1 != ''
    lines[height / 3] = Center(m1)
    lines[height / 3 + 2] = Center(m2)
  endif

  if xoff > 0
    var pad = repeat(' ', xoff)
    map(lines, (_, v) => pad .. v)
  endif
  if yoff > 0
    lines = repeat([''], yoff) + lines
  endif
  setbufline(buf, 1, lines)
  redraw
enddef

def DeadScreen()
  Render('GAME OVER  score ' .. score, flap_name .. ' retry   ' .. quit_key .. ' quit')
enddef

def ReadyScreen()
  Render(flap_name .. ' to flap', quit_key .. ' to quit')
enddef

# Small burst at the bird; the timer keeps running until the sparks fade.
def Die()
  state = 'dead'
  dead_at = reltime()
  Record()
  var cy = y > height - 2.0 ? height - 2.0 : y
  sparks = []
  for i in range(9)
    var a = Rnd() * 6.2832
    var sp = 4.0 + Rnd() * 7.0
    add(sparks, [BX + BW / 2.0, cy, cos(a) * sp * 1.6, sin(a) * sp - 4.0, 0.0, 0.25 + Rnd() * 0.25])
  endfor
  DeadScreen()
enddef

def StepSparks(dt: float)
  var i = 0
  while i < len(sparks)
    var p = sparks[i]
    p[4] += dt
    if p[4] >= p[5]
      remove(sparks, i)
      continue
    endif
    p[3] += 30.0 * dt
    p[0] += p[2] * dt
    p[1] += p[3] * dt
    i += 1
  endwhile
enddef

def Tick(_id: number)
  if state == 'ready'
    return
  endif
  var now = reltime()
  var dt = reltimefloat(reltime(last, now))
  last = now
  if dt > 0.05
    dt = 0.05
  endif

  if state == 'dead'
    StepSparks(dt)
    if empty(sparks) && timer != -1
      timer_stop(timer)
      timer = -1
    endif
    DeadScreen()
    return
  endif

  flap_t += dt
  vy += GRAVITY * dt
  y += vy * dt
  if y < 0.0
    y = 0.0
    vy = 0.0
  endif

  var speed = SPEED0 + 0.4 * score
  if speed > SPEED_MAX
    speed = SPEED_MAX
  endif
  var dx = speed * dt
  scroll += dx

  var row = float2nr(y)
  var hit = row >= height - 1
  for i in range(len(pxs))
    pxs[i] -= dx
    var ix = float2nr(floor(pxs[i]))
    if ix < BX + BW && ix + PW > BX + 1
      if row < pgs[i] || row >= pgs[i] + GAP
        hit = true
      endif
    elseif !pdone[i] && ix + PW <= BX + 1
      pdone[i] = true
      score += 1
    endif
  endfor

  while len(pxs) > 1 && pxs[0] < -PW
    remove(pxs, 0)
    remove(pgs, 0)
    remove(pdone, 0)
  endwhile
  if float2nr(pxs[-1]) <= width - SPACING
    add(pxs, width + 0.0)
    add(pgs, NextGap(pgs[-1]))
    add(pdone, false)
  endif

  if hit
    Die()
  else
    Render()
  endif
enddef

export def Flap()
  if state == 'play'
    vy = FLAP_V
    flap_t = 0.0
  elseif state == 'ready'
    state = 'play'
    vy = FLAP_V
    flap_t = 0.0
    last = reltime()
    timer = timer_start(FRAME_MS, Tick, {repeat: -1})
  elseif reltimefloat(reltime(dead_at)) > 0.5
    Reset()
    ReadyScreen()
  endif
enddef

export def Quit()
  bwipeout!
enddef

export def Cleanup()
  if buf > 0
    Record()
  endif
  if timer != -1
    timer_stop(timer)
    timer = -1
  endif
  if cursor_hidden
    &t_ve = saved_ve
    echoraw("\e[?25h")
    cursor_hidden = false
  endif
  buf = 0
enddef

# Size the field to the window: at most 72x26 (so difficulty is the same on any
# screen), shrinking to fit small windows, centred in big ones. False if the
# window can't hold the minimum 40x15 (14 playfield rows + header).
def Fit(): bool
  var ids = win_findbuf(buf)
  if empty(ids)
    return false
  endif
  var wi = getwininfo(ids[0])[0]
  var aw = wi.width - wi.textoff
  var ah = wi.height
  if aw < 40 || ah < 15
    return false
  endif
  width = min([aw, 72])
  height = min([ah - 1, 26])
  xoff = (aw - width) / 2
  yoff = (ah - height - 1) / 2
  return true
enddef

export def Resize()
  if buf == 0 || !Fit()
    return  # too small: keep the last good size (cropped) until it grows again
  endif
  if y > height - 2.0
    y = height - 2.0
  endif
  var hi = height - 2 - GAP
  for i in range(len(pgs))
    if pgs[i] > hi
      pgs[i] = hi
    endif
  endfor
  var total = yoff + height + 1
  var n = getbufinfo(buf)[0].linecount
  if n > total
    deletebufline(buf, total + 1, n)
  endif
  if state == 'ready'
    Reset()
    ReadyScreen()
  elseif state == 'dead'
    DeadScreen()
  endif  # while playing, the next frame redraws
enddef

# Map-ready form of a key: a single char or key notation like <Space>.
def Lhs(k: string): string
  return k == '|' ? '<Bar>' : k == '<' ? '<lt>' : k == ' ' ? '<Space>' : k
enddef

# g:flap_key: a key (string) or several (list), e.g. 'k', '<CR>', ['x', '<Up>'].
# Default: <Space>, <Up>, <CR>, k.
def ReadKeys()
  var cfg = get(g:, 'flap_key', [])
  var items: list<any> = type(cfg) == v:t_list ? cfg : [cfg]
  flap_keys = mapnew(items, (_, v) => type(v) == v:t_string ? v : string(v))
  filter(flap_keys, (_, v) => v != '')
  if empty(flap_keys)
    flap_keys = ['<Space>', '<Up>', '<CR>', 'k']
  endif
  var names = {'<space>': 'SPACE', '<cr>': 'ENTER', '<up>': 'UP', '<esc>': 'ESC'}
  var first = flap_keys[0]
  flap_name = get(names, tolower(first), first == ' ' ? 'SPACE' : first)
  # q quits, unless q is the flap key
  quit_key = index(flap_keys, 'q') >= 0 ? '<Esc>' : 'q'
enddef

# Idempotent: leave the game window with nothing but our own highlighting
# (no colorcolumn, trailing-whitespace/spell reds, cursorline, plugin matches...).
export def Clean()
  if cleaning || buf == 0 || bufnr('%') != buf
    return
  endif
  cleaning = true
  setlocal nonumber norelativenumber nocursorline nocursorcolumn nowrap nolist
  setlocal nospell nofoldenable foldcolumn=0 signcolumn=no colorcolumn=
  setlocal textwidth=0 scrolloff=0 sidescrolloff=0 conceallevel=0 syntax=
  execute 'setlocal fillchars=eob:\ '
  syntax clear
  clearmatches()
  highlight default FlappyPipe ctermfg=34 guifg=#2e9e44 cterm=bold gui=bold
  highlight default FlappyBird ctermfg=220 guifg=#ffd33d cterm=bold gui=bold
  highlight default FlappyGround ctermfg=137 guifg=#a8743a
  highlight default FlappySpark ctermfg=214 guifg=#ffa631 cterm=bold gui=bold
  matchadd('FlappyPipe', '[|#=\[\]]\+')
  matchadd('FlappyBird', '[\\/-](.>')
  matchadd('FlappySpark', "[*+']\\+")
  matchadd('FlappyGround', '[.:]\+')
  cleaning = false
enddef

def Setup()
  setlocal buftype=nofile bufhidden=wipe noswapfile nobuflisted nomodeline

  # No pause: every key but the flap keys and q does nothing (':' included).
  for c in range(33, 126)
    var ch = nr2char(c)
    execute 'noremap <buffer> <nowait> <silent> ' .. Lhs(ch) .. ' <Nop>'
  endfor
  for k in ['<Space>', '<CR>', '<Up>', '<Down>', '<Left>', '<Right>', '<BS>', '<Tab>']
    execute 'noremap <buffer> <nowait> <silent> ' .. k .. ' <Nop>'
  endfor
  execute 'noremap <buffer> <nowait> <silent> ' .. Lhs(quit_key) .. ' <Cmd>call flappy#Quit()<CR>'
  for k in flap_keys
    execute 'noremap <buffer> <nowait> <silent> ' .. Lhs(k) .. ' <Cmd>call flappy#Flap()<CR>'
  endfor

  Clean()

  # Other plugins re-apply their window options/matches from autocmds. Ours are
  # defined last, so they run last and win. Only fires on events, never per frame.
  augroup flappy
    autocmd!
    autocmd BufWipeout <buffer> call flappy#Cleanup()
    autocmd VimLeavePre * call flappy#Cleanup()
    autocmd VimResized * call flappy#Resize()
    if exists('##WinResized')
      autocmd WinResized * call flappy#Resize()
    endif
    autocmd BufEnter,BufWinEnter,WinEnter,TabEnter,VimEnter,FileType,Syntax,ColorScheme * call flappy#Clean()
    autocmd OptionSet colorcolumn,cursorline,cursorcolumn,spell,list,number,relativenumber,syntax call flappy#Clean()
  augroup END

  if !has('gui_running') && exists('*echoraw')
    saved_ve = &t_ve
    &t_ve = ''
    echoraw("\e[?25l")
    cursor_hidden = true
  endif
enddef

export def Start()
  if buf > 0 && bufexists(buf)
    echo 'flappy: already running'
    return
  endif
  noautocmd tabnew
  buf = bufnr('%')
  LoadBest()
  ReadKeys()
  Setup()
  if !Fit()
    bwipeout!
    redraw
    # short on purpose: a longer message forces a hit-enter prompt in narrow windows
    echohl ErrorMsg | echomsg 'flappy: need 40x15' | echohl None
    return
  endif
  srand()
  setline(1, repeat([''], yoff + height + 1))
  Reset()
  ReadyScreen()
enddef

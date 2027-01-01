import sys, io
path = sys.argv[1]
s = io.open(path, 'r', encoding='latin-1').read()
if 'FRIEND_TILE' in s:
    print('ALREADY'); sys.exit(0)
old_list = '''local ClassicMatchList = {
  { HomeTeamID = 1, AwayTeamID = 10, data = {},  StadiumID1 = 156, StadiumID2 = 246  }
}'''
new_list = '''local ClassicMatchList = {
  { HomeTeamID = 1, AwayTeamID = 10, data = {},  StadiumID1 = 156, StadiumID2 = 246  },
  { HomeTeamID = 5, AwayTeamID = 20, data = {},  StadiumID1 = 156, StadiumID2 = 246, friend = true } -- FRIEND_TILE
}'''
if old_list not in s:
    print('LIST_NOT_FOUND'); sys.exit(1)
s = s.replace(old_list, new_list)
old_play = '''function MainHub:PlayMatch(data)
  local currentMatchIndex = data.id + 1'''
new_play = '''function MainHub:PlayMatch(data)
  local currentMatchIndex = data.id + 1
  if ClassicMatchList[currentMatchIndex] and ClassicMatchList[currentMatchIndex].friend then
    -- FRIEND_TILE
    self:showPopupWithOkButton("JOGAR COM AMIGO", "FRIEND TILE CLICK OK")
    self.nav.Event(nil, "evt_to_friend")
    return
  end'''
if old_play not in s:
    print('PLAY_NOT_FOUND'); sys.exit(1)
s = s.replace(old_play, new_play)
io.open(path, 'w', encoding='latin-1').write(s)
print('HUB_INJECTED')

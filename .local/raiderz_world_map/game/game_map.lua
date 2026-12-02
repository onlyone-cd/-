--[[
	Game map LUA script
--]]

--===================================================================================================================>
--  ##########                                                                 ##########                               #
--    ##     #                                                                   ##     ##                              #
--    ##     #              #                                                    ##      ##                             #
--    ##                    #                                                    ##      ###                            #
--    ##                   ##                                                    ##       ##                            #
--    ##    #  ##### #### ######  ## ###   #####    ## #### #####      #####     ##       ##     #####  ####   ###      #
--    #######    ##   #    ##    #### #   ##   ##  ####   ##    ##    ##   ##    ##       ##    ##   ##  ##     #       #
--    ##    #    ### #     ##     ##     ##    ##   ##    ##    ##   ##    ##    ##       ##   ##    ##  ###   #        #
--    ##    #     ###      ##     ##     ########   ##    ##    ##   ########    ##       ##   ########   ##   #        #
--    ##           ##      ##     ##     ##         ##    ##    ##   ##          ##       ##   ##         ##   #        #
--    ##      #   ####     ##     ##     ##         ##    ##    ##   ##          ##      ##    ##          ## #         #
--    ##      #   #  ##    ##     ##     ###        ##    ##    ##   ###         ##      ##    ###         ## #         #
--    ##     ##  #   ###   ##     ##      ###       ##    ##    ##    ###        ##    ###      ###         ##          #
--  ########## ###   ####   #### #####     ######  ####  ####  ####    ######  #########         ######     ##          #
--                                                                                                                      #
--                                          Desenvolvedor de jogos online                                               #
--                                            http://raiderzbr.com.br                                                   #
--====================================================================================================================-->

-- Global instance
luaMap = {};
luaMap.m_nFieldID = 0;

luaMap.m_fUpdateTimer = gamefunc:GetUpdateTime();
luaMap.m_fFrameOpacity = 0.0;

-- Default Position
luaMap.nDefaultX	= 60;
luaMap.nDefaultY	= 50;


-- OnShowMapFrame
function luaMap:OnShowMapFrame()

	-- Show
	if ( frmMap:GetShow() == true)  then
	

		--luaMap.m_fFrameOpacity = 5.0;
		luaMap:RefreshMapInfo();
		
		
	-- Hide
	else
	
		tbcMapTabCtrl:SetSelIndex(0);
		luaMap.m_nFieldID = 0;
		mapFieldMap:AddMarkerArtisan( 0);
		mapMiniMap:AddMarkerArtisan( 0);
	end
	
	
	luaGame:ShowWindow( frmMap);
end





-- OnUpdateMapFrame
function luaMap:OnUpdateMapFrame()

	local bVisibleFrame = false;
	
	local fCurr = gamefunc:GetUpdateTime();
	local fElapsed = ( fCurr - luaMap.m_fUpdateTimer) * 0.003;
	luaMap.m_fUpdateTimer = fCurr;
	
	if ( frmSimpleMap:IsMouseIncluded() == true)  then
	
		luaMap.m_fFrameOpacity = math.min( 0.6,  luaMap.m_fFrameOpacity + fElapsed);

		bVisibleFrame = true;
	else
	
		luaMap.m_fFrameOpacity = math.max( 0.0,  luaMap.m_fFrameOpacity - fElapsed);
	end
	
	frmSimpleMap:SetOpacity( luaMap.m_fFrameOpacity);
end




-- RefreshMapInfo
function luaMap:RefreshMapInfo()

	luaMap:RefreshFieldMap();
	--luaMap:RefreshWorldMapInfo();
	luaMap:RefreshSimpleMap();
end





-- RefreshFieldMap
function luaMap:RefreshFieldMap()

	if ( frmMap:GetShow() == false)  then  return;
	end

	if ( tbcMapTabCtrl:GetSelIndex() ~= 0)  then  return;
	end
	
	local nFieldID = 0;
	local nCurrentFieldID = gamefunc:GetCurrentFieldID();
	if ( luaMap.m_nFieldID == 0)  then
	
		nFieldID = nCurrentFieldID;
	else
	
		nFieldID = luaMap.m_nFieldID;
	end	

	if ( nFieldID == nCurrentFieldID)  then
	
		btnMyLoc:Enable(false);
	    btnSimpleMap:Enable(true);
	    btnShowIcon:Enable(true);
	else
	
		btnMyLoc:Enable(true);
	    btnSimpleMap:Enable(false);
		btnShowIcon:Enable(false);
	end	

	btnWorldMap:Enable(true);
	
	local strName = gamefunc:GetFieldName( nFieldID);
	labFieldName:SetText( strName);
	
	mapFieldMap:UpdateInfo( nFieldID);
end




-- RefreshSimpleMap
function luaMap:RefreshSimpleMap()

	if ( frmSimpleMap:GetShow() == false)  then  return;
	end

	local nFieldID = gamefunc:GetCurrentFieldID();

	mapSimpleMap:UpdateInfo( nFieldID);
end




-- RefreshWorldMapInfo
function luaMap:RefreshWorldMapInfo()

	if ( frmMap:GetShow() == false)  then  return;
	end

	if ( tbcMapTabCtrl:GetSelIndex() ~= 1)  then  return;
	end
	
	local nCurField = gamefunc:GetCurrentFieldID();
	local nMapCount = 1;
	
	for  i = 0, (gamefunc:GetFieldListCount() - 1)  do
	
		local nID = gamefunc:GetFieldID( i);
		
		local bShow = gamefunc:IsShowFieldMap( nID);
		
		if (gamefunc:IsServerModeExpo() == false) then
			if (nID == 8891) then
				bShow = false;
			elseif (nID == 8892) then
				bShow = false;
			end
		end
		
		if ( bShow == true ) then
					
			local strName = gamefunc:GetFieldName( nID);
			
			local _window = rawget( _G, "btnMap" .. nMapCount);
			_window:SetText( strName);
			_window:SetIcon();			
			_window:SetUserData( nID);
			
			if ( nCurField == nID) then
				_window:SetIcon("iconGear");
				_window:SetIconSize(20,20);
			end
			
			nMapCount = nMapCount + 1;
		end
	end
	
end





-- OnClickMoveToMyLocation
function luaMap:OnClickMoveToMyLocation()

	tbcMapTabCtrl:SetSelIndex(0);

	luaMap.m_nFieldID = 0;
	
	mapFieldMap:ResetDragOffset();
	
	luaMap:RefreshFieldMap();
end





-- OnClickFieldMapOption
function luaMap:OnClickFieldMapOption()

	btnShowCraftIcon:SetCheck( gameoption:IsShowCraftIcon());
	btnShowShopIcon:SetCheck( gameoption:IsShowShopIcon());
	btnShowAreaIcon:SetCheck( gameoption:IsShowAreaIcon());
	btnShoQuestIcon:SetCheck( gameoption:IsShowQuestIcon());

	local px, py = gamefunc:GetCursorPos();
	local width, height = pmFieldMapOption:GetSize();
	px = px - width;
	pmFieldMapOption:SetPosition( px, py);
	pmFieldMapOption:BringToTop();
	pmFieldMapOption:Show( true);
	pmFieldMapOption:SetFocus();
end





function luaMap:MoveField( nFieldID)

	tbcMapTabCtrl:SetSelIndex(0);
	luaMap.m_nFieldID = nFieldID;
	luaMap:RefreshFieldMap();

end




function luaMap:OnClickSimpleMap()


	if ( frmSimpleMap:GetShow() == true)  then

		frmSimpleMap:Show(false);
		
	else
	
		frmMap:Show(false);
		frmSimpleMap:Show(true);
		
	end

end





-- OnNcHitTestSimpleMap
function luaMap:OnNcHitTestSimpleMap()

	local x, y, w, h = frmSimpleMap:GetWindowRect();
	x = x + 5;
	y = y + 5;
	w = w - 10;
	h = h - 10;

	local px, py = gamefunc:GetCursorPos();
	if ( px >= x)  and  ( px < (x + w))  and  ( py >= y)  and  ( py < (y + h))  then

		EventArgs.hittest = HITTEST.CAPTION;
		return true;

	else

		EventArgs.hittest = HITTEST.NOWHERE;
	end

	return false;
end





-- OnShowSimpleMapFrame
function luaMap:OnShowSimpleMapFrame()

	-- Show
	if ( frmSimpleMap:GetShow() == true)  then
	
		frmMap:Show(false);
	
		luaMap:RefreshSimpleMap();
	
		-- simplemap 상태 저장
		gamefunc:SetCharAccountParam( "SimpleMap", "show", "true" );	
		
	-- Hide
	else
		
		-- simplemap 상태 저장
		gamefunc:SetCharAccountParam( "SimpleMap", "show", "false" );
	
	end
	
	--luaGame:ShowWindow( frmSimpleMap);
end





function luaMap:OnClickWorldMap()

	tbcMapTabCtrl:SetSelIndex(1);
    --luaMap:RefreshWorldMapInfo();
    
    btnMyLoc:Enable(true);
    btnWorldMap:Enable(false);
    btnSimpleMap:Enable(false);
    btnShowIcon:Enable(true);
end





function luaMap:OnSizeMapFrame()

	local width, height = gamefunc:GetWindowSize();
	width = width - 10;
	height = height - 10;
	
	local x, y, w, h = EventArgs:GetItemRect();
    local bRetVal = false;

    if ( w < 480)  then			w = 480;	bRetVal = true;
    elseif ( w > width)  then   w = width;	bRetVal = true;
    end
    
    if ( h < 540)  then			h = 540;	bRetVal = true;
    elseif ( h > height)  then	h = height; bRetVal = true;
    end

    EventArgs:SetItemRect( x, y, w, h);

	mapFieldMap:OnSize();

    return bRetVal;
end





function luaMap:SetFullSize()

	local rWidth, wHeight = gamefunc:GetWindowSize();
	local width = rWidth - 100;		-- 최대크기제한
	local height = wHeight - 100;
	
	local rwidth = height - (540 - 480); -- 프레임 간격
	
	local x = (rWidth - rwidth) * 0.5;
	local y = 50;

    frmMap:SetRect( x, y, rwidth, height);
    --mapFieldMap:SetScale(0.4);
	mapFieldMap:OnSize();

	luaMap:SimpleMapRePosition();
end




function luaMap:SimpleMapRePosition()

	local sx, sy, sw, sh = frmMap:GetWindowRect();
	-- gamedebug:Log("sx = " .. sx .. " sy = " .. sy .. " sw = " .. sw .. " sh = " .. sh)
	
	local tx, ty, tw, th = frmSimpleMap:GetWindowRect();
	-- gamedebug:Log("tx = " .. tx .. " ty = " .. ty .. " tw = " .. tw .. " th = " .. th)
	
	frmSimpleMap:SetPosition(sx+sw-tw-15, sy+30);
end




-- RestoreUIPosition
function luaMap:RestoreUIPosition()

	luaGame:RestoreUIPosition( frmMap);
	
	local strName = frmMap:GetName();
	local w, h = gamefunc:GetAccountParam( strName, "w"), gamefunc:GetAccountParam( strName, "h");
	if ( w == nil)  or  ( h == nil)  then
		luaMap:SetFullSize();
		return;
	end
	
	w, h = tonumber( w), tonumber( h);
	frmMap:SetSize( w, h);

    local _scale = gamefunc:GetAccountParam( "mapFieldMap", "scale")  or  1.0;
    mapFieldMap:SetScale( _scale);

    if ( gamefunc:GetAccountParam( "frmMap", "hold") ~= nil)  then  btnHoldMap:SetCheck( true);
    end

    --if ( gamefunc:GetAccountParam( "mapFieldMap", "fullscale") ~= nil)  then  mapFieldMap:SetFullScale( true);
    --end
end





-- RecordUIPosition
function luaMap:RecordUIPosition()

	luaGame:RecordUIPosition( frmMap);
	
	local strName = frmMap:GetName();
	local w, h = frmMap:GetSize();
	
	gamefunc:SetAccountParam( strName, "w", w);
	gamefunc:SetAccountParam( strName, "h", h);
	
	gamefunc:SetAccountParam( "mapFieldMap", "scale", mapFieldMap:GetScale());

	if ( btnHoldMap:GetCheck() == true)  then  gamefunc:SetAccountParam( "frmMap", "hold", "1");
	end

	--if ( mapFieldMap:IsFullScale() == true)  then  gamefunc:SetAccountParam( "mapFieldMap", "fullscale", "1");
	--end	
end

-- ResetUIMap
function luaMap:ResetUIMap()

	-- map은 가운데
	local nWinW, nWinH	= gamefunc:GetWindowSize();
	local nW, nH		= frmMap:GetSize();
	
	local nX			= ( nWinW - nW ) * 0.5;
	
	frmMap:SetPosition( nX, luaMap.nDefaultY );
	mapFieldMap:SetScale( 1.0 );
	btnHoldMap:SetCheck( false );
	
end

-- ResetUISimpleMap
function luaMap:ResetUISimpleMap()

	luaMap:SimpleMapRePosition();
	
end
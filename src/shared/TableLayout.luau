--!strict
-- Shared measurements for the 3D table, in studs. The table template in
-- ServerStorage was built from these same numbers.
local Layout = {}

Layout.TABLE_Y = 3.7 -- height of the felt above the table's Origin part
Layout.CARD_SIZE = Vector3.new(2.5, 0.05, 1.8)
Layout.SEAT_RADIUS = 9.4 -- stools
Layout.SLOT_RADIUS = 5.0 -- face-down / face-up cards in front of each seat
Layout.SLOT_SPACING = 2.05

-- A frame on the felt at the table centre whose +Z axis points at seat p.
function Layout.seatFrame(origin: CFrame, p: number, seatCount: number): CFrame
	return origin * CFrame.new(0, Layout.TABLE_Y, 0) * CFrame.Angles(0, (p - 1) * 2 * math.pi / seatCount, 0)
end

return Layout

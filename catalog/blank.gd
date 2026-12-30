extends RefCounted

static var dot: Texture2D

static func texture() -> Texture2D:
	if not dot:
		var img := Image.create(2,2,false,Image.FORMAT_RGB8)
		img.fill(Color.GRAY)
		dot = ImageTexture.create_from_image(img)
	return dot

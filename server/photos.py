from io import BytesIO

from fastapi import HTTPException, UploadFile
from PIL import Image, ImageOps, UnidentifiedImageError

MAX_BYTES = 5 * 1024 * 1024
MAX_PIXELS = 20_000_000
IMAGE_FORMATS = {"image/jpeg": "JPEG", "image/png": "PNG"}


def clean_photo(upload: UploadFile):
    expected_format = IMAGE_FORMATS.get(upload.content_type)
    if not expected_format:
        raise HTTPException(422, "Choose a JPEG or PNG photo.")
    raw = upload.file.read(MAX_BYTES + 1)
    if len(raw) > MAX_BYTES:
        raise HTTPException(413, "The photo exceeds 5 MiB.")
    try:
        with Image.open(BytesIO(raw), formats=list(IMAGE_FORMATS.values())) as source:
            if (
                source.format != expected_format
                or source.width * source.height > MAX_PIXELS
            ):
                raise ValueError("Unexpected file format or dimensions")
            if getattr(source, "is_animated", False):
                raise ValueError("Animated images are unsupported")
            clean = ImageOps.exif_transpose(source).convert("RGB")
            clean.thumbnail((1600, 1600), Image.Resampling.LANCZOS)
            clean.info.clear()
            with BytesIO() as output:
                clean.save(output, "JPEG", quality=85)
                return output.getvalue()
    except (
        UnidentifiedImageError,
        OSError,
        Image.DecompressionBombError,
        SyntaxError,
        ValueError,
    ):
        raise HTTPException(422, "Invalid JPEG or PNG photo.") from None

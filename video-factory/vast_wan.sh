#!/usr/bin/env bash
set -eo pipefail
mkdir -p /workspace
cd /workspace
if [ -f /venv/main/bin/activate ]; then
    source /venv/main/bin/activate
fi
for py in /venv/main/bin/python /opt/conda/bin/python python3 python; do
    if "$py" -c 'import torch; assert torch.cuda.is_available(); print(torch.cuda.get_device_name())' 2>/dev/null; then
        break
    fi
done
"$py" -c 'import torch; assert torch.cuda.is_available(), "CUDA unavailable"'
if [ ! -f darkrec-comfy/main.py ]; then
    curl -fsSL --retry 3 https://codeload.github.com/Comfy-Org/ComfyUI/tar.gz/refs/heads/master -o comfy.tar.gz
    mkdir -p darkrec-comfy
    tar -xzf comfy.tar.gz -C darkrec-comfy --strip-components=1
fi
cd darkrec-comfy
fetch_model() {
    local target="models/$1"
    if [ -f "$target" ] && [ "$(stat -c %s "$target")" = "$3" ]; then return; fi
    mkdir -p "$(dirname "$target")"
    curl -fsSL --retry 3 --connect-timeout 20 --max-time 780 \
        "https://huggingface.co/Comfy-Org/$2/resolve/main/split_files/$1" -o "$target.partial"
    test "$(stat -c %s "$target.partial")" = "$3"
    mv "$target.partial" "$target"
}
fetch_model diffusion_models/wan2.2_ti2v_5B_fp16.safetensors Wan_2.2_ComfyUI_Repackaged 9999658848 &
diffusion=$!
fetch_model text_encoders/umt5_xxl_fp8_e4m3fn_scaled.safetensors Wan_2.1_ComfyUI_repackaged 6735906897 &
encoder=$!
fetch_model vae/wan2.2_vae.safetensors Wan_2.2_ComfyUI_Repackaged 1409400960 &
vae=$!
mkdir -p api-root
touch api-root/index.html
grep -vE '^comfyui-(workflow-templates|embedded-docs|frontend-package)' requirements.txt > api-requirements.txt
if command -v uv >/dev/null; then
    UV_HTTP_TIMEOUT=15 UV_HTTP_RETRIES=1 uv pip install --python "$py" -r api-requirements.txt ||
        uv pip install --python "$py" -r api-requirements.txt --index-url https://pypi.tuna.tsinghua.edu.cn/simple
else
    "$py" -m pip install --disable-pip-version-check -q -r api-requirements.txt
fi
wait "$diffusion"
wait "$encoder"
wait "$vae"
exec "$py" main.py --listen 127.0.0.1 --port 8188 --front-end-root "$PWD/api-root" --disable-all-custom-nodes --preview-method none

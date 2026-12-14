function sendMarker(code)
% SENDMARKER 无参数时初始化实验室 Cogent 端口并置零，传入数字时写码。
% 0 表示复位。写入失败直接报错，实际接收情况要在脑电软件中核对。
global cogent  % Cogent 的 config_io 用这个全局变量返回驱动状态
if nargin == 0
    if isempty(which('config_io'))
        error('找不到 Cogent 的 config_io，未进行硬件打标。');
    end
    config_io;
    if cogent.io.status ~= 0 || isempty(which('outp'))
        error('Cogent 端口初始化失败，请检查公用电脑的驱动。');
    end
    code = 0;
end
address = hex2dec('3FF8');  % 师兄示例的地址，只在确认过的公用电脑上使用
outp(address, code);
end

function sent = sendMarker(eventCode) %#ok<INUSD>
% SENDMARKER 硬件打标接入点。当前由实验流程调用 SEGMENT_START。
% TODO：收到课题组打标代码后，使用 eventCode 映射事件，确认实际发送后返回 true。
sent = false;
end

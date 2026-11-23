classdef BleLink < handle
    % BLELINK  Text-line link to the biped over Bluetooth LE, Nordic UART Service (see SPEC.md section 6).
    %   The PC writes command lines to the RX characteristic; the robot sends replies, events and telemetry
    %   as notifications on TX (split into 20-byte packets, so lines are re-assembled here).
    properties (Constant)
        SERVICE = "6E400001-B5A3-F393-E0A9-E50E24DCCA9E"
        RX      = "6E400002-B5A3-F393-E0A9-E50E24DCCA9E"   % PC -> robot (write)
        TX      = "6E400003-B5A3-F393-E0A9-E50E24DCCA9E"   % robot -> PC (notify)
        DATA    = "6E400004-B5A3-F393-E0A9-E50E24DCCA9E"   % PC -> robot binary, write with response (firmware update)
    end
    properties
        LineFcn = []                 % @(line) called for every complete line from the robot
        Name = "ABC-Biped"
        Rssi = NaN                   % signal strength seen at the last scan [dBm]
        Address = ""                 % remembered after the first scan: reconnects skip the scan
    end
    properties (Access = private)
        dev = []
        rxc = []
        txc = []
        datc = []
        buf = ''
        lastWrite = []
    end
    methods
        function connect(obj, name)
            % scan for the robot by name, connect, subscribe to its notifications
            if nargin > 1 && strlength(string(name)) > 0, obj.Name = string(name); end
            obj.disconnect();
            if strlength(obj.Address) > 0          % known robot: connect without scanning (2 tries; Windows is flaky)
                for attempt = 1:2
                    try
                        obj.dev = ble(obj.Address); break
                    catch
                        obj.dev = []; pause(1.0);      % e.g. "already exists in the workspace" while Windows releases it
                    end
                end
            end
            if isempty(obj.dev)
                list = blelist("Name", obj.Name, "Timeout", 6);
                if height(list) == 0
                    error('biped:notFound', 'Robot "%s" not found. Is it powered, and is the PC''s Bluetooth on?', obj.Name);
                end
                if any(strcmp(list.Properties.VariableNames, 'RSSI')), obj.Rssi = double(list.RSSI(1)); end
                obj.Address = string(list.Address(1));
                obj.dev = ble(obj.Address);
            end
            obj.rxc = characteristic(obj.dev, obj.SERVICE, obj.RX);
            obj.txc = characteristic(obj.dev, obj.SERVICE, obj.TX);
            obj.buf = '';
            obj.txc.DataAvailableFcn = @(src, ~) obj.onData(src);
            subscribe(obj.txc);
        end

        function disconnect(obj)
            try, if ~isempty(obj.txc), unsubscribe(obj.txc); end, catch, end
            obj.txc = []; obj.rxc = []; obj.datc = [];
            if ~isempty(obj.dev), try, delete(obj.dev); catch, end, pause(0.5); end   % let Windows release it
            obj.dev = [];
        end

        function tf = isConnected(obj)
            tf = false;
            try, tf = ~isempty(obj.dev) && isvalid(obj.dev) && obj.dev.Connected; catch, end
        end

        function send(obj, line)
            % one command line (commands are short, so one write fits the 20-byte BLE packet)
            % (no Connected check here: Windows reports "not connected" for a moment right after connecting while the
            % write works; a real loss makes write() fail, and the app's link check catches it)
            if isempty(obj.rxc), error('biped:notConnected', 'not connected'); end
            % space writes >= 40 ms apart (the robot also queues every write, this is extra margin)
            if ~isempty(obj.lastWrite), w = toc(obj.lastWrite); if w < 0.04, pause(0.04 - w); end, end
            write(obj.rxc, uint8([char(line) newline]), "withoutresponse");
            obj.lastWrite = tic;
        end

        function writeData(obj, bytes)
            % one binary write to the data characteristic, with response: returns once the robot has taken it
            if isempty(obj.dev), error('biped:notConnected', 'not connected'); end
            if isempty(obj.datc)
                try
                    obj.datc = characteristic(obj.dev, obj.SERVICE, obj.DATA);
                catch
                    error('biped:noOta', ['The robot''s firmware has no Bluetooth update channel. Upload a firmware with Ota.h ' ...
                          'once over USB. (If it has one, turn the PC''s Bluetooth off and on: Windows may remember the old services.)']);
                end
            end
            write(obj.datc, uint8(bytes(:)'), "withresponse");
            obj.lastWrite = tic;
        end

        function delete(obj), obj.disconnect(); end
    end

    methods (Access = private)
        function onData(obj, src)
            try
                d = read(src, 'oldest');
            catch
                return
            end
            obj.buf = [obj.buf char(d(:)')];
            k = find(obj.buf == newline, 1);
            while ~isempty(k)
                line = strtrim(obj.buf(1:k-1)); obj.buf = obj.buf(k+1:end);
                if ~isempty(line) && ~isempty(obj.LineFcn), obj.LineFcn(line); end
                k = find(obj.buf == newline, 1);
            end
            if numel(obj.buf) > 500, obj.buf = ''; end   % junk without line ends
        end
    end
end
